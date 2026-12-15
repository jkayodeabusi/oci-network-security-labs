# OCI-NET.04 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 4.1 Network Firewall policy [steps 24–26]

> ⚠️ The firewall bills **$2.75 per hour** from the moment it's created. Build the policy first, because policies are free, and create the firewall only when you're ready to test.

1. **Identity & Security → Network firewall policies → Create network firewall policy**. Name `oci-net-fw-policy`.
2. Open the policy:
   - **Address lists → Create**: `spokes`, type IP, addresses `10.20.0.0/16`, `10.21.0.0/16`.
   - **Services → Create**, type TCP:
     - `web-https`: 443
     - `app-8080`: 8080
     - `db-oracle`: 1521–1522

     **Fixed (N4):** ports belong in *services*. *Applications* are ICMP types only.
   - **Service lists → Create**: `east-west-apps` = `app-8080` + `db-oracle`.
   - **URL lists → Create**: `allowed-updates` = `*.oracle.com`, `*.oraclecloud.com`.
3. **Security rules**, in this exact order:

   | # | Name | Source | Destination | Service / URL | Action |
   |---|---|---|---|---|---|
   | 1 | `inspect-spoke-to-spoke-apps` | spokes | spokes | east-west-apps | **Inspect**, Intrusion detection |
   | 2 | `allow-oracle-updates` | spokes | any | URL allowed-updates | Allow |
   | 3 | `default-deny` | any | any | any | Drop |

   **Fixed (N5, N6):** the source put an *INSPECT with no conditions* rule above the deny. An empty condition matches everything, so the deny never fired. It also used 443 for the app tier, which listens on 8080. Switch rule 1 to **Intrusion prevention** after about two weeks of clean IDS logs.

## 4.2 Firewall [step 27]

1. **Network firewalls → Create network firewall**. Name `oci-net-network-firewall`, policy `oci-net-fw-policy`.
2. VCN `oci-net-hub`, subnet `oci-net-hub-fw-subnet`, IPv4 address `10.100.0.20`.
3. Creation takes about 30–40 minutes.
4. **Logging → Log groups → Create** `oci-net-fw-logs`. Then enable logs on the firewall: **Traffic log** `oci-net-fw-trafficlog` and **Threat log** `oci-net-fw-threatlog`.
5. **Fixed (N7):** send traffic to it. In `oci-net-hub-drg-ingress-rt` and `oci-net-hub-nat-return-rt`, change every **Private IP 10.100.0.10** target to **10.100.0.20**. Then stop and terminate `oci-net-hub-router`.

## 4.3 Zero Trust Packet Routing [steps 28–30]

Do this in the **home region**.

1. **Identity & Security → Zero Trust Packet Routing**. If it's off, click **Enable ZPR**.
2. **Security attribute namespaces → Create**. Compartment **root**, name `oci-net-tiers`.
3. In the namespace → **Create security attribute**:
   - `tier`, type **A list of values**: `web`, `app`, `db`, `admin`
   - `vcn`, type A list of values: `prod`

   **Fixed (X4):** ZPR statements are scoped to a VCN through the VCN's own attribute, so the namespace needs a `vcn` key too.
4. **ZPR policies → Create ZPR policy**, compartment root, one statement each. Use **Manual editor**:
   ```
   oci-net-internet-to-web:
   in oci-net-tiers.vcn:prod VCN allow '0.0.0.0/0' to connect to oci-net-tiers.tier:web endpoints with protocol='tcp/443'
   in oci-net-tiers.vcn:prod VCN allow '0.0.0.0/0' to connect to oci-net-tiers.tier:web endpoints with protocol='tcp/80'

   oci-net-web-to-app:
   in oci-net-tiers.vcn:prod VCN allow oci-net-tiers.tier:web endpoints to connect to oci-net-tiers.tier:app endpoints with protocol='tcp/8080'

   oci-net-app-to-db:
   in oci-net-tiers.vcn:prod VCN allow oci-net-tiers.tier:app endpoints to connect to oci-net-tiers.tier:db endpoints with protocol='tcp/1521-1522'
   in oci-net-tiers.vcn:prod VCN allow '10.0.2.0/24' to connect to oci-net-tiers.tier:db endpoints with protocol='tcp/1521-1522'

   oci-net-deny-web-to-db:
   in oci-net-tiers.vcn:prod VCN deny oci-net-tiers.tier:web endpoints to connect to oci-net-tiers.tier:db endpoints
   ```
   The second app-to-db line lets OCI-NET.05's network load balancer (unlabelled, in the db subnet) health-check the database.

   **Fixed (X4, N9):** the source's `Allow 'ns'.Tier='web' … using endpoint TCP/8080` doesn't parse. `deny` is real and evaluated first. It's kept to record intent, not for audit.
5. **Fixed (X5):** label the **VCN** and the **endpoints**, not subnets. Subnets can't carry security attributes.
   - `oci-net-prod-vcn` → **Security attributes → Add**: `oci-net-tiers.vcn` = `prod`, mode **Enforce**.
   - Create three instances (Oracle Linux 9, A1.Flex 1 OCPU / 2 GB, no public IP). Each needs the cloud-init in [terraform/listener-cloud-init.sh.tftpl](terraform/listener-cloud-init.sh.tftpl), with `${port}` replaced by 8080 (web, app) or 1521 (db).

     | Name | Subnet | Private IP | NSG | Security attribute |
     |---|---|---|---|---|
     | `oci-net-zpr-web` | oci-net-prod-web | 10.0.0.10 | oci-net-prod-nsg-web | `oci-net-tiers.tier` = web |
     | `oci-net-zpr-app` | oci-net-prod-app | 10.0.1.10 | oci-net-prod-nsg-app | tier = app |
     | `oci-net-zpr-db` | oci-net-prod-db | 10.0.2.10 | oci-net-prod-nsg-db | tier = db |

     Instance → **More actions → Security attributes → Add**, mode Enforce.

## 4.4 Prove it

Path Analyzer, TCP:

| Source → destination | Port | Expected |
|---|---|---|
| 10.0.0.10 → 10.0.1.10 | 8080 | Reachable |
| 10.0.1.10 → 10.0.2.10 | 1521 | Reachable |
| 10.0.0.10 → 10.0.2.10 | 1521 | Not reachable |

**Break it:** in `oci-net-prod-nsg-db`, add an ingress rule: TCP 1521–1522 from NSG `oci-net-prod-nsg-web`. Run the third analysis again. It's still blocked, now by ZPR. Delete the rule.

## 4.5 VTAP [step 31]

1. Create a collector instance `oci-net-vtap-collector` in `oci-net-prod-app` at 10.0.1.20. Give it a new NSG `oci-net-vtap-collector-nsg` allowing UDP 4789 from 10.0.0.0/16.
2. **Networking → VCNs → oci-net-prod-vcn → Capture filters → Create**: `oci-net-capture-all`, type VTAP, rules *Include* ingress and egress.
3. **VTAPs → Create VTAP**: `oci-net-app-vtap`.
   - Source: **VNIC** of `oci-net-zpr-app`.
   - Target: **VNIC** of the collector.
   - Capture filter `oci-net-capture-all`. Enabled.
4. On the collector, run `sudo tcpdump -ni any udp port 4789`. Curl the app from the web instance, and the mirrored packets arrive VXLAN-wrapped.

Delete the VTAP and the collector when you're done.
