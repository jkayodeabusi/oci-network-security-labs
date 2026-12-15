# ADR-001: Path Analyzer and flow logs together, Logging Analytics optional

**Status:** accepted · **Project:** OCI-NET.06 · **Date:** 2026-12-15

## Context
On-call needs to say within minutes whether a connectivity problem is the network, and where.

## Options
|  | A. Path Analyzer only | B. Flow logs only | C. Both (chosen) + optional Logging Analytics |
|---|---|---|---|
| Shows where config stops a path | Yes | No | Yes |
| Shows what really happened | No | Yes | Yes |
| Works when no traffic was sent | Yes | No | Yes |
| Cost | Free | Free up to the logging allowance | LA billed after its free tier |

## Decision
**C.** Path Analyzer reads the configuration; flow logs record ACCEPT and REJECT. A REJECT on the destination subnet means a list or NSG dropped it; no record at all usually means routing never delivered it. Logging Analytics is behind `enable_logging_analytics`.

## Consequences
- Five saved tests carry their expected verdict in the name, so a wrong verdict is obvious.
- Logging Analytics queries use valid syntax (review N16).

Threats this addresses: [threat notes](threat-notes.md).
