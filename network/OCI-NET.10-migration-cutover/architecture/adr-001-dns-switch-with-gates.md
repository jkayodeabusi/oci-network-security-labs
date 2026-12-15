# ADR-001: A one-variable DNS switch, gated by alarms

**Status:** accepted · **Project:** OCI-NET.10 · **Date:** 2026-12-15

## Context
AgbabuLLC wants a cutover that is one change forward and one change back, and a yes/no answer before making it.

## Options
|  | A. Manual DNS edits | B. Weighted traffic split | C. Variable switch + alarm gates (chosen) |
|---|---|---|---|
| Rollback | Manual, error-prone | Re-weight | Same variable set back |
| Decision basis | Judgement | Charts | Alarm states read by a script |
| Complexity | Low | Higher | Low |

## Decision
**C.** www is pinned to on-prem the day before, then `www_override_ip = ""` moves it to the OCI LB on GO.

## Consequences
- The TTL must be lowered at least one old-TTL period before cutover.
- A gate that never fires is untested: rehearse NO-GO by stopping the app endpoint.

Threats this addresses: [threat notes](threat-notes.md).
