# ADR-001: Events rules for named changes, a connector for root writes

**Status:** accepted · **Project:** OCI-SEC.06 · **Date:** 2026-12-15

## Context
The SOC needs CIS-style alerts and a catch-all for anything written in the root compartment.

## Options
|  | A. Events rules only | B. Connector filter only | C. Both (chosen) |
|---|---|---|---|
| Precise event types | Yes | Harder | Yes |
| Catch-all by method and compartment | No | Yes | Yes |

## Decision
**C.** Five Events rules for named changes, plus a connector over _Audit filtered to write methods in root.

## Consequences
- Event type names must match what services emit; use the console's Validate rule list.
- Logging Analytics is optional and billed after its free tier.

Threats this addresses: [threat notes](threat-notes.md).
