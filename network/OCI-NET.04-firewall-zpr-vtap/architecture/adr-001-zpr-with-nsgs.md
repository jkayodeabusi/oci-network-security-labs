# ADR-001: ZPR as a second layer on top of NSGs, not a replacement

**Status:** accepted · **Project:** OCI-NET.04 · **Date:** 2026-12-15

## Context
Auditors found that one mistyped NSG rule could expose the database. AgbabuLLC wanted a control that follows the workload rather than its IP and that holds even when an NSG is wrong.

## Options
|  | A. NSGs only | B. ZPR only | C. NSGs + ZPR (chosen) |
|---|---|---|---|
| Survives one wrong NSG rule | No | Yes | Yes |
| Rules follow the workload | Per VNIC | Per attribute | Both |
| Path Analyzer names the blocker | Yes | Yes | Yes |
| Operational risk | Low | A missing allow breaks traffic | A flow needs both, so each change is reviewed twice |

## Decision
**C.** NSGs stay as the familiar first layer; ZPR policies allow only web→app 8080, app→db 1521-1522 and the NLB health checks, with an explicit web→db deny. Attributes go on the VCN and the endpoints, never subnets (review X5).

## Consequences
- Every new flow needs an NSG rule **and** a ZPR statement. That's the point.
- Health checks are flows too: the NLB subnet → tier:db allow exists because a missing one silently fails backends.
- ZPR statements follow Oracle's grammar (review X4); the source's syntax wouldn't parse.

Threats this addresses: [threat notes](threat-notes.md).
