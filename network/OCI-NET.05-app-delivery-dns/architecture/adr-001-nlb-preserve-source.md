# ADR-001: A private NLB with source IP preservation in front of the database

**Status:** accepted · **Project:** OCI-NET.05 · **Date:** 2026-12-15

## Context
The app needs one stable address for the database, and the DBA wants real client IPs in audit records. A load balancer in the middle normally hides them.

## Options
|  | A. Connect to the DB's IP | B. Flexible LB (layer 7) | C. NLB with is_preserve_source (chosen) |
|---|---|---|---|
| Stable address if the DB moves | No | Yes | Yes |
| Client IP visible to the DB | Yes | No (proxy) | Yes |
| Suits 1521 (TCP) | Yes | No | Yes |
| NSG impact | None | Admit the LB | Admit the app tier **and** the NLB subnet for health checks |

## Decision
**C.** A private NLB on 1521 with `is_preserve_source = true` and FIVE_TUPLE hashing.

## Consequences
- Because the source is preserved, NSG db must admit the app tier itself, not the NLB.
- Health checks come from the NLB's subnet, so a narrow 1521 rule from the db subnet is needed.
- Internal clients use the name in the private view, so the NLB IP can change without code changes.

Threats this addresses: [threat notes](threat-notes.md).
