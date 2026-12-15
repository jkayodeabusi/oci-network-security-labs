# ADR-001: Remote peering through the primary hub, not direct to the spokes

**Status:** accepted · **Project:** OCI-NET.07 · **Date:** 2026-12-15

## Context
AgbabuLLC needs London–Frankfurt connectivity for replication and failover tests, without losing the inspection point.

## Options
|  | A. RPC routes straight to spokes | B. RPC via the hub next hop (chosen) | C. VPN over the internet between regions |
|---|---|---|---|
| Private backbone | Yes | Yes | No |
| Inspected | No | Yes, both ways | Depends |
| Extra route tables | None | from-rpc table + one from-hub rule | CPE objects per region |

## Decision
**B.** from-hub sends 10.200/16 to the RPC attachment; from-rpc sends returning traffic to the hub attachment. OCI-NET.03's `extra_hub_to_drg_cidrs` adds the DR range to the hub.

## Consequences
- Needs a paid account: Free Tier can't subscribe to a second region (review N18).
- The hub next hop now carries DR traffic too; size it accordingly.

Threats this addresses: [threat notes](threat-notes.md).
