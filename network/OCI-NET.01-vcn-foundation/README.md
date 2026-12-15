# OCI-NET.01 · VCN foundation and segmentation

Obattin Inc. needs a production network and a non-production network that can't reach each other, plus three tiers in production where each tier talks only to the next one.

## What you build

```
                        Internet
                           │
                     ┌─────┴─────┐
                     │ IGW       │                         Oracle Services Network
┌────────────────────┴───────────┴──── oci-net-prod-vcn 10.0.0.0/16 ─────────┐   ▲
│ oci-net-prod-web 10.0.0.0/24  public-rt  0/0 → IGW        NSG web :443/:80  │   │ SGW
│ oci-net-prod-app 10.0.1.0/24  private-rt 0/0 → NAT, OSN → SGW  NSG app :8080 (from web)
│ oci-net-prod-db  10.0.2.0/24  isolated-rt OSN → SGW only  NSG db :1521-1522 (from app)
└──────────────────────────────┬───────────────────────────────────────────────┘
                               │ prod-vcn-attach
                     ┌─────────┴─────────┐
                     │ oci-net-shared-drg │   ← OCI-NET.02/03/07 attach here
                     └─────────┬─────────┘
                               │ nonprod-vcn-attach
┌──────────────────────────────┴───── oci-net-nonprod-vcn 10.1.0.0/16 ───────┐
│ oci-net-nonprod-app 10.1.1.0/24 · oci-net-nonprod-db 10.1.2.0/24 (private)  │
└──────────────────────────────────────────────────────────────────────────────┘
```

- 1 DRG (`oci-net-shared-drg`), 2 VCNs, 5 subnets.
- Gateways: an internet gateway for the web tier only, NAT gateways for outbound traffic, and service gateways for Oracle services without the internet.
- 3 NSGs that chain web → app → db. They hold every port opening.
- Explicit security lists that carry only ICMP. The default list of a new VCN allows SSH from 0.0.0.0/0 (review X6). A broad "all from 10.0.0.0/8" list rule would also cancel the NSG tiers, because lists and NSGs are a union.
- A DRG route table `oci-net-drg-rt-isolated-vcns` for both VCN attachments. It imports routes only from IPSec tunnels and FastConnect, so prod and non-prod learn on-prem and never each other.

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.01-vcn-foundation/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: NSGs for the tiers, security lists only as a narrow baseline](architecture/adr-001-nsgs-for-tiers.md) and [threat notes](architecture/threat-notes.md)

## Needs

- An OCI tenancy and a compartment you can manage networking in.
- Terraform ≥ 1.5 with the OCI CLI config, or OCI Resource Manager. See [../../docs/deploy.md](../../docs/deploy.md).

## Cost

$0. VCNs, subnets, gateways, NSGs and a DRG have no hourly charge. NAT gateway data processing is billed per GB, and a lab moves almost nothing.

## Deploy

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # fill in tenancy, region, compartment
terraform init && terraform apply
```

Prefer the console? Follow [console-guide.md](console-guide.md). It builds the same thing with the same names, so later projects find it either way.

## Prove it

| Check | How | Expected |
|---|---|---|
| Tier isolation | Networking → VCNs → oci-net-prod-vcn → NSGs → oci-net-prod-nsg-db → Security rules | Only TCP 1521-1522 **from oci-net-prod-nsg-app** |
| DB has no internet | Route Tables → oci-net-prod-isolated-rt | One rule, OSN → service gateway |
| No public SSH | Security Lists → oci-net-prod-web-sl | No rule with port 22 from 0.0.0.0/0 |
| Both VCNs on the DRG | DRGs → oci-net-shared-drg → VCN attachments | `prod-vcn-attach`, `nonprod-vcn-attach` ATTACHED, table `oci-net-drg-rt-isolated-vcns` |
| Prod can't reach non-prod | Path Analyzer 10.0.1.10 → 10.1.1.10 TCP 22 | Not reachable: no DRG route |

OCI-NET.04 and OCI-NET.06 put real instances into these subnets and test the paths with Path Analyzer.

## Switches other projects flip here

| Variable | Set by | Effect |
|---|---|---|
| `route_onprem_via_drg = true` | OCI-NET.02 | private-rt sends `onprem_cidr` (192.168.0.0/16) to the DRG, and the app NSG admits 8080 from on-prem |
| `zpr_vcn_value = "prod"` | OCI-NET.04 | labels the prod VCN `oci-net-tiers.vcn:prod` so ZPR policies apply in it |

## Clean up

Destroy the projects in reverse order (10 → 1), then run `terraform destroy` here. A VCN won't delete while anything is still attached to it. See [../../scripts/teardown-order.md](../../scripts/teardown-order.md).

## Fixes from the source document

- **X6:** explicit security lists replace the default list, which allows SSH from 0.0.0.0/0.
- **N1:** the on-prem route on the VCN route table is required, not "belt and suspenders". BGP-learned routes land in the DRG route table, not the VCN route table.
- The non-prod VCN gets the same tiered shape as prod, minus the public tier.
- **Prod/non-prod separation:** the source attaches both VCNs to the DRG's default table, which routes them to each other. Here a dedicated table imports on-prem routes only.
- **Security lists vs NSGs:** no broad internal rule in the lists, because it would override the NSG tiers (lists and NSGs are a union).
