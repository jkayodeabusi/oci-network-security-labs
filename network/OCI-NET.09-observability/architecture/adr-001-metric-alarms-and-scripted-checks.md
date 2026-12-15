# ADR-001: Metric alarms for health, scripted re-runs for configuration

**Status:** accepted · **Project:** OCI-NET.09 · **Date:** 2026-12-15

## Context
The NOC wants to hear about failures first, and proof that the key paths still work.

## Options
|  | A. Audit-event rules for tunnels | B. Metric alarms (chosen) | C. Path Analyzer scheduler |
|---|---|---|---|
| Sees a tunnel going down | No: it's a state change, not an API call (review N23) | Yes: TunnelState | n/a |
| Re-runs saved tests | n/a | n/a | Doesn't exist (review N24) |

## Decision
**B** for health, plus `scripts/run-path-tests.sh` from cron or CI for the saved tests.

## Consequences
- The script searches the result JSON for reachability fields, because the format isn't documented.
- Logging Analytics is optional and billed after its free tier.

Threats this addresses: [threat notes](threat-notes.md).
