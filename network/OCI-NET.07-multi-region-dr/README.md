# OCI-NET.07 · Multi-region disaster recovery network

If London fails, AgbabuLLC runs from Frankfurt. This project builds a DR hub and peers the two DRGs with a Remote Peering Connection. Traffic between regions still crosses the primary hub's inspection point.

## What you build

```
 uk-london-1 (primary)                                         eu-frankfurt-1 (DR)
 spokes 10.20/16, 10.21/16                                     oci-net-dr-hub 10.200.0.0/16
   │                                                             fw subnet 10.200.0.0/24
   ▼                                                             rt: 10.0.0.0/8 → DR DRG · 0/0 → NAT · OSN → SGW
 oci-net-shared-drg ── oci-net-rpc-primary ══ backbone ══ oci-net-rpc-dr ── oci-net-dr-drg
   from-hub table: + 10.200/16 → rpc-to-dr                  dr-drg-rt-from-vcn: 10.0.0.0/8 → RPC
   from-rpc table: 10.20/16, 10.21/16 → hub-attach (inspection first)
```

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.07-multi-region-dr/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Remote peering through the primary hub, not direct to the spokes](architecture/adr-001-rpc-through-hub.md) and [threat notes](architecture/threat-notes.md)

## Needs

- OCI-NET.01 and OCI-NET.03.
- **A paid account with the DR region subscribed** (Governance → Region management). Free Tier tenancies get the home region only (review N18).

## Cost

- RPC: no charge for the connection; cross-region data transfer is billed per GB.
- VCN, DRG, NAT and SGW in the DR region: no hourly charge.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # region + dr_region
terraform init && terraform apply
```

Then re-apply **OCI-NET.03** with `extra_hub_to_drg_cidrs = ["10.200.0.0/16"]`, so the hub's forwarding subnet sends DR-bound traffic back to the DRG.

## Prove it

| Check | Expected |
|---|---|
| DRG → Remote peering connection attachments, both regions | `oci-net-rpc-primary` and `oci-net-rpc-dr` show **Peered** |
| `oci-net-drg-rt-from-hub` → Get all route rules | `10.200.0.0/16 → rpc-to-dr` |
| Path Analyzer `spoke-a to DR hub tcp 8080` | hops: spoke-a → DRG → hub next hop → DRG → RPC → DR DRG → DR VCN |

## DR failover for www

OCI-NET.05's steering policy already has a secondary answer. When you build a load balancer in the DR region, set OCI-NET.05 `secondary_answer_ip` to its public IP. If the primary health check fails, `www` answers with the DR address.

## Clean up

1. Re-apply OCI-NET.03 with `extra_hub_to_drg_cidrs = []`.
2. `terraform destroy` here. The RPC pair is deleted, and the rules this project added to `oci-net-drg-rt-from-hub` go with it.

## Fixes from the source document

- **N17:** the DR VCN had no route back to the primary ranges. It now routes 10.0.0.0/8 to the DR DRG. On the primary side, traffic from the RPC goes through the hub first (the `from-rpc` table), so both directions are inspected.
- **N18:** the region subscription and paid account are called out.
- **X1:** the DR hub uses 10.200.0.0/16, which doesn't overlap anything.
