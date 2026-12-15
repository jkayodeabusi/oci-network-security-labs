# OCI-SEC.02 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document. Compartment `oci-sec-network` throughout.

## 2.1 Hub VCN [steps 10–13]

1. VCN `oci-sec-hub-vcn`, 10.0.0.0/16, DNS label `hub`.
2. Gateways:
   - Internet gateway `oci-sec-hub-igw`
   - NAT `oci-sec-hub-nat`
   - Service gateway `oci-sec-hub-sgw` (All … Services)
3. **Fixed (X6, X9):** security lists:
   - `oci-sec-hub-dmz-sl`: ICMP echo from 10.0.0.0/8, ICMP 3/4 from anywhere, egress all.
   - `oci-sec-hub-fw-sl`: **all** from 10.0.0.0/8 (the router forwards any port), ICMP 3/4, egress all.

   Never use the default list, which has SSH from 0.0.0.0/0.
4. Subnets:
   - `oci-sec-hub-dmz` 10.0.0.0/24, **public**, list `oci-sec-hub-dmz-sl`.
   - `oci-sec-hub-fw` 10.0.1.0/24, private, list `oci-sec-hub-fw-sl`.
5. Router: create instance `oci-sec-hub-router` (OL9, A1 1 OCPU/2 GB) in `oci-sec-hub-fw` with private IP `10.0.1.10`, no public IP. Use the cloud-init from OCI-NET.03 section 3.2. Then VNIC → **Skip source/destination check**.

## 2.2 Spoke and DRG [steps 14–16]

1. VCN `oci-sec-spoke-vcn`, 10.1.0.0/16, DNS label `spoke`.
2. Security list `oci-sec-spoke-sl`: ICMP echo from 10.0.0.0/8, ICMP 3/4, egress all.
3. Route table `oci-sec-spoke-rt`: 0.0.0.0/0 → DRG `oci-sec-drg`. Create the DRG first.
4. Subnets, both private, using `oci-sec-spoke-rt` and `oci-sec-spoke-sl`:
   - `oci-sec-spoke-app` 10.1.0.0/24
   - `oci-sec-spoke-db` 10.1.1.0/24
5. DRG `oci-sec-drg`, with two DRG route tables:
   - `oci-sec-drg-rt-from-hub`: 10.1.0.0/16 → spoke attachment.
   - `oci-sec-drg-rt-from-spoke`: 0.0.0.0/0 → hub attachment.
6. Hub route tables:

   | Name | Rules | Attach to |
   |---|---|---|
   | `oci-sec-hub-dmz-rt` | 0/0 → IGW; **10.1.0.0/16 → private IP 10.0.1.10** | subnet `oci-sec-hub-dmz` |
   | `oci-sec-hub-fw-rt` | 0/0 → NAT; All … Services → SGW; 10.1.0.0/16 → DRG | subnet `oci-sec-hub-fw` |
   | `oci-sec-hub-drg-ingress-rt` | 0/0 → private IP 10.0.1.10; 10.0.0.0/24 → private IP 10.0.1.10 | hub DRG attachment |
   | `oci-sec-hub-nat-return-rt` | 10.1.0.0/16 → private IP 10.0.1.10 | NAT gateway |

   **Fixed (S20):** the source's DMZ table has only 0/0 → IGW, so DMZ → spoke never routes. **Fixed (X2):** transit needs the router as next hop.
7. Attachments:
   - `hub-attach`: DRG table `oci-sec-drg-rt-from-hub`, VCN table `oci-sec-hub-drg-ingress-rt`.
   - `spoke-attach`: DRG table `oci-sec-drg-rt-from-spoke`.

## 2.3 NSGs [steps 17–18]

| NSG (VCN) | Ingress |
|---|---|
| `oci-sec-nsg-web` (hub) | TCP 443, 80 from 0.0.0.0/0; TCP 8080 from 10.0.0.0/24 (LB health checks) |
| `oci-sec-nsg-app` (spoke) | TCP 8080 from **CIDR 10.0.0.0/24**; TCP 22 from the Bastion's private IP /32 (add after 2.5) |
| `oci-sec-nsg-db` (spoke) | TCP 1521–1522 from NSG `oci-sec-nsg-app`; TCP 22 from the Bastion's private IP /32 |

All three also get egress all.

**Fixed (S6):** the source makes the app NSG accept "from NSG oci-sec-nsg-web", but that NSG lives in another VCN, and NSG rules can only reference NSGs in the same VCN. The DMZ CIDR stands in. OCI-SEC.08 adds identity-based control with ZPR.

## 2.4 Test endpoints

Three instances (OL9, A1 1/2, no public IP). Use the cloud-init from [terraform/listener-cloud-init.sh.tftpl](terraform/listener-cloud-init.sh.tftpl), with `${port}` set to 8080 for web and app, and 1521 for db. Under **Oracle Cloud Agent**, enable the **Bastion** plugin.

| Name | Subnet | IP | NSG |
|---|---|---|---|
| `oci-sec-web-endpoint` | oci-sec-hub-dmz | 10.0.0.10 | oci-sec-nsg-web |
| `oci-sec-app-endpoint` | oci-sec-spoke-app | 10.1.0.10 | oci-sec-nsg-app |
| `oci-sec-db-endpoint` | oci-sec-spoke-db | 10.1.1.10 | oci-sec-nsg-db |

## 2.5 Bastion [step 19]

1. **Identity & Security → Bastion → Create bastion**: `ocisecbastion`, target VCN `oci-sec-spoke-vcn`, subnet `oci-sec-spoke-app`.
2. **Fixed (S7):** CIDR block allowlist = **your public IP /32**. The source's 10.0.0.0/8 is a private range, so your laptop could never connect.
3. Max session TTL 60 minutes.
4. Copy the bastion's **private endpoint IP** into the two NSG SSH rules in 2.3.

## 2.6 Load balancer and WAF [step 20]

1. Load balancer `oci-sec-dmz-lb`: public, flexible 10/10 Mbps, subnet `oci-sec-hub-dmz`, NSG `oci-sec-nsg-web`.
   - Backend 10.0.0.10:8080, health check HTTP `/health`.
   - Listener `oci-sec-http` on HTTP :80.
2. **Identity & Security → Web application firewall → Policies → Create** `oci-sec-waf-policy`:
   - **Actions**: `block-403` (Return HTTP response 403, body `{"blocked": "oci-sec-waf"}`) and `rate-limit-429` (429).
   - **Protections → Request protection rule** `owasp-core`, action `block-403`, body inspection on. Capabilities, latest version of each:

     | Key | What it is |
     |---|---|
     | 9300000 | Local File Inclusion |
     | 9320000 / 9320001 | Remote Code Execution (Unix / Windows) |
     | 9330000 | PHP injection |
     | 9410000 | Cross-site scripting |
     | 9420000 | SQL injection |

     **Fixed (S8):** the source calls 9300000 "OWASP CRS v3.3", but it's LFI, and 9200000 isn't "response header stripping". Check keys in the console's capability list.
   - **Rate limiting** rule `1000-per-minute-per-ip`: 1000 requests / 60 s, action `rate-limit-429`, duration 300 s.
   - **Enforcement point**: **Add firewall** → load balancer `oci-sec-dmz-lb`.

   **Fixed (S8):** the source never attaches the policy, so nothing is protected.

## 2.7 Check

Run the README's *Prove it* table.
