# ADR-001: Site-to-Site VPN now, FastConnect behind a switch

**Status:** accepted · **Project:** OCI-NET.02 · **Date:** 2026-12-15

## Context
AgbabuLLC needs a private path from 192.168.0.0/16 into OCI now, and a path that doesn't depend on the internet later. FastConnect needs a carrier circuit and bills per port-hour; Site-to-Site VPN has no hourly charge.

## Options
|  | A. VPN only | B. FastConnect only | C. VPN now, FastConnect on the same DRG later (chosen) |
|---|---|---|---|
| Available today | Yes | Only once a carrier provisions it | Yes |
| Depends on the internet | Yes | No | Until FastConnect is live |
| Hourly cost | None | Port-hours | None until enable_fastconnect |
| Re-addressing to add the other | n/a | n/a | None: same DRG, same tables |

## Decision
**C.** Two BGP tunnels give AgbabuLLC a working, redundant link today. The FastConnect virtual circuit is in the same Terraform behind `enable_fastconnect = false` and attaches to the same DRG, so turning it on changes no addressing and no VCN routes.

## Consequences
- Until FastConnect is live, bandwidth and latency follow the internet path.
- When both exist, BGP decides the preferred path; set the CPE's AS-path or local preference so FastConnect wins.
- Without a real peer the tunnels stay DOWN; that's expected in the lab.

Threats this addresses: [threat notes](threat-notes.md).
