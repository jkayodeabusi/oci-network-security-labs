# OCI-SEC.08 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document. Home region.

## 8.1 Namespace and attributes [step 47]

1. **Identity & Security → Zero Trust Packet Routing**. If ZPR is off, **Enable**.
2. **Security attribute namespaces → Create**, compartment root: `oci-sec-tiers`.
3. Attributes, each type **A list of values**:
   - `tier`: `web`, `app`, `db`
   - `vcn`: `hub`, `spoke`

## 8.2 Policies [step 48]

**ZPR policies → Create**, compartment root, manual editor. One policy per block:

```
oci-sec-web-tier
in oci-sec-tiers.vcn:hub VCN allow '10.0.0.0/24' to connect to oci-sec-tiers.tier:web endpoints with protocol='tcp/8080'

oci-sec-web-to-app
allow oci-sec-tiers.tier:web endpoints in oci-sec-tiers.vcn:hub VCN to connect to oci-sec-tiers.tier:app endpoints with protocol='tcp/8080' in oci-sec-tiers.vcn:spoke VCN

oci-sec-app-to-db
in oci-sec-tiers.vcn:spoke VCN allow oci-sec-tiers.tier:app endpoints to connect to oci-sec-tiers.tier:db endpoints with protocol='tcp/1521-1522'

oci-sec-bastion-ssh
in oci-sec-tiers.vcn:spoke VCN allow '10.1.0.0/24' to connect to oci-sec-tiers.tier:app endpoints with protocol='tcp/22'
in oci-sec-tiers.vcn:spoke VCN allow '10.1.0.0/24' to connect to oci-sec-tiers.tier:db endpoints with protocol='tcp/22'
```

**Fixed (X4):** the source's statements don't parse. The console validates each statement on save.

The web-tier statement lets the load balancer (unlabelled, in the DMZ) keep reaching the web endpoint. The Bastion statement keeps admin SSH working. Leave either out and ZPR drops that traffic too.

## 8.3 Apply the labels [step 49]

**Fixed (X5):** the source labels **subnets**, which can't carry security attributes. Label the VCNs and the endpoints instead:

| Resource | Attribute | Mode |
|---|---|---|
| VCN `oci-sec-hub-vcn` | `oci-sec-tiers.vcn` = hub | Enforce |
| VCN `oci-sec-spoke-vcn` | `oci-sec-tiers.vcn` = spoke | Enforce |
| Instance `oci-sec-web-endpoint` | `oci-sec-tiers.tier` = web | Enforce |
| Instance `oci-sec-app-endpoint` | `oci-sec-tiers.tier` = app | Enforce |
| Instance `oci-sec-db-endpoint` | `oci-sec-tiers.tier` = db | Enforce |

On each resource: **More actions → Security attributes → Add**.

## 8.4 Prove it [step 50]

**Fixed (S20):** the source's "denied by ZPR" test from 10.0.0.10 to 10.1.1.10 would have failed on **routing**, because the DMZ had no route to the spoke. OCI-SEC.02 adds that route, so the test is meaningful.

Path Analyzer, TCP:

| Source → destination | Port | Expected |
|---|---|---|
| 10.0.0.10 → 10.1.0.10 | 8080 | Reachable |
| 10.1.0.10 → 10.1.1.10 | 1521 | Reachable |
| 10.0.0.10 → 10.1.1.10 | 1521 | Not reachable |

Break it: in `oci-sec-nsg-db`, add ingress TCP 1521 from CIDR 10.0.0.0/24. Run the third test again. It's still blocked, and the result names the ZPR policy evaluation. Remove the rule.
