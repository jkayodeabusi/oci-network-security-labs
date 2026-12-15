# ADR-001: A private-IP next hop in the hub instead of a NAT gateway target

**Status:** accepted · **Project:** OCI-NET.03 · **Date:** 2026-12-15

## Context
The source design pointed the hub's DRG attachment route table at a NAT gateway. A route table attached to a DRG attachment can only target a private IP, a service gateway or an LPG (review X2), so that design can't be built.

## Options
|  | A. NAT gateway as the target (source) | B. Forwarding VM's private IP (chosen) | C. Network Firewall's private IP |
|---|---|---|---|
| Allowed by OCI | No | Yes | Yes |
| Inspects traffic | No | Forwards only (lab) | Yes, with IDS |
| Cost | n/a | Always Free A1 | Paid per hour (see COST.md) |
| Swap later | n/a | One variable: next_hop_ip | Target of that swap |

## Decision
**B for the lab, C in production.** The router VM proves the routing with no hourly cost. OCI-NET.04 switches `next_hop_ip` to 10.100.0.20 and `deploy_router_vm = false`, and every route table follows.

## Consequences
- The router is a single point of failure while it's in use. The managed firewall removes that.
- Both directions must cross the same IP; the NAT return table exists only for that.
- Spoke ranges 10.20/16 and 10.21/16 were chosen so they don't overlap prod and non-prod (review X1).

Threats this addresses: [threat notes](threat-notes.md).
