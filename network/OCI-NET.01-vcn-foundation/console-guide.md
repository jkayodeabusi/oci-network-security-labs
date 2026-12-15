# OCI-NET.01 · Console click-through

This builds the same network as the Terraform, with the same names. Source step numbers are in brackets. **Fixed:** marks a step that differs from the source document, and the reason is in [docs/source-review.md](../../docs/source-review.md).

Before you start: pick a compartment (for example `oci-net-lab`) and a region. Every step below uses that compartment.

## 1.1 Shared DRG [step 1]

1. **Networking → Customer connectivity → Dynamic routing gateways → Create DRG**.
2. Name `oci-net-shared-drg`, then **Create**. Wait for **Available**.

## 1.2 Production VCN [steps 2–5]

1. **Networking → Virtual cloud networks → Create VCN**.
   - Name `oci-net-prod-vcn`. IPv4 CIDR `10.0.0.0/16`. DNS label `prod`.
   - **Create VCN**.
2. Gateways, from the VCN page → **Gateways**:
   - **Internet gateway**: `oci-net-prod-igw`.
   - **NAT gateway**: `oci-net-prod-nat`.
   - **Service gateway**: `oci-net-prod-sgw`, with services **All <region> Services In Oracle Services Network**.
3. **Route tables → Create route table**, three times:

   | Name | Rules |
   |---|---|
   | `oci-net-prod-public-rt` | 0.0.0.0/0 → Internet gateway `oci-net-prod-igw` |
   | `oci-net-prod-private-rt` | 0.0.0.0/0 → NAT gateway `oci-net-prod-nat`; *All … Services* (service CIDR) → service gateway `oci-net-prod-sgw` |
   | `oci-net-prod-isolated-rt` | *All … Services* (service CIDR) → service gateway `oci-net-prod-sgw` |

4. **Fixed (X6):** **Security lists → Create security list**, twice. Then edit the VCN's *Default Security List* and delete its SSH-from-0.0.0.0/0 rule, or simply never attach it.

   | Name | Ingress | Egress |
   |---|---|---|
   | `oci-net-prod-web-sl` | TCP 443 from 0.0.0.0/0; TCP 80 from 0.0.0.0/0; ICMP 8 (echo) from 10.0.0.0/8; ICMP 3,4 from 0.0.0.0/0 | all to 0.0.0.0/0 |
   | `oci-net-prod-private-sl` | ICMP 8 (echo) from 10.0.0.0/8; ICMP 3,4 from 0.0.0.0/0 | all to 0.0.0.0/0 |

   **Fixed:** don't add "all from 10.0.0.0/8" to these lists. Security lists and NSGs are a **union**, so a packet passes if either allows it. A broad security-list rule silently cancels the NSG tiers in 1.5. Every port opening lives in an NSG.

5. **Subnets → Create subnet**, three times. All are regional.

   | Name | CIDR | Access | Route table | Security list | DNS label |
   |---|---|---|---|---|---|
   | `oci-net-prod-web` | 10.0.0.0/24 | Public | oci-net-prod-public-rt | oci-net-prod-web-sl | web |
   | `oci-net-prod-app` | 10.0.1.0/24 | Private | oci-net-prod-private-rt | oci-net-prod-private-sl | app |
   | `oci-net-prod-db` | 10.0.2.0/24 | Private | oci-net-prod-isolated-rt | oci-net-prod-private-sl | db |

## 1.3 Attach prod to the DRG [step 6]

**Fixed:** the source attaches both VCNs to the DRG's default route table. That table imports every VCN attachment, so prod and non-prod could route to each other. Give them a table that only learns on-prem routes instead.

1. **DRGs → oci-net-shared-drg → Import route distributions → Create**. Name `oci-net-import-onprem-only`, then add statements:
   - Priority 1: match **Attachment type = IPSec tunnel**, action Accept.
   - Priority 2: match **Attachment type = Virtual circuit**, action Accept.
2. **DRG route tables → Create DRG route table** `oci-net-drg-rt-isolated-vcns`. Tick **Enable import route distribution** and choose `oci-net-import-onprem-only`.
3. **VCN attachments → Create virtual cloud network attachment**. Name `prod-vcn-attach`, VCN `oci-net-prod-vcn`. Under advanced options, set DRG route table `oci-net-drg-rt-isolated-vcns`.

## 1.4 Non-production VCN [steps 7–8]

1. Create VCN `oci-net-nonprod-vcn`, CIDR `10.1.0.0/16`, DNS label `nonprod`.
2. Gateways: NAT `oci-net-nonprod-nat`, and service gateway `oci-net-nonprod-sgw` (All … Services). **No internet gateway.**
3. Route table `oci-net-nonprod-private-rt`: 0.0.0.0/0 → NAT, and *All … Services* → SGW.
4. Security list `oci-net-nonprod-private-sl`: all from 10.0.0.0/8, ICMP 3,4 from 0.0.0.0/0, egress all.
5. Subnets, both private, both using that route table and security list:
   - `oci-net-nonprod-app`, 10.1.1.0/24
   - `oci-net-nonprod-db`, 10.1.2.0/24
6. DRG attachment `nonprod-vcn-attach`, DRG route table `oci-net-drg-rt-isolated-vcns`.

## 1.5 NSGs [steps 9–10]

In `oci-net-prod-vcn` → **Network security groups → Create network security group**:

| NSG | Ingress rules | Egress |
|---|---|---|
| `oci-net-prod-nsg-web` | TCP 443 from CIDR 0.0.0.0/0 · TCP 80 from CIDR 0.0.0.0/0 | all to 0.0.0.0/0 |
| `oci-net-prod-nsg-app` | TCP 8080 from **Network security group** `oci-net-prod-nsg-web` | all to 0.0.0.0/0 |
| `oci-net-prod-nsg-db` | TCP 1521–1522 from **Network security group** `oci-net-prod-nsg-app` | all to 0.0.0.0/0 |

Create the NSGs first, then add the rules. The app and db rules need the other NSG to exist already.

## 1.6 Check

- The NSG list shows three NSGs. Opening `oci-net-prod-nsg-db` shows a single ingress rule, from the app NSG.
- `oci-net-drg-rt-isolated-vcns` → **Get all route rules**: empty until OCI-NET.02 brings on-prem routes. Neither VCN appears in it.
- **Network Command Center → Network visualizer**, region view: both VCNs hang off `oci-net-shared-drg`.

## Later switches

- After OCI-NET.02: edit `oci-net-prod-private-rt` and `oci-net-nonprod-private-rt`, and add 192.168.0.0/16 → DRG `oci-net-shared-drg`. Also add an ingress rule to `oci-net-prod-nsg-app`: TCP 8080 from 192.168.0.0/16. **Fixed (N1):** this route is required, because BGP routes are learned into the DRG, never into a VCN route table.
- After OCI-NET.04: on `oci-net-prod-vcn`, go to **More actions → Security attributes → Add** and set `oci-net-tiers.vcn = prod` (mode Enforce).
