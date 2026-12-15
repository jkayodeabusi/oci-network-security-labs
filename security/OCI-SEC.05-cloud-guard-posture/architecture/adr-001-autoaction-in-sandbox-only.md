# ADR-001: Auto-remediation in the sandbox, prevention in workloads

**Status:** accepted · **Project:** OCI-SEC.05 · **Date:** 2026-12-15

## Context
AgbabuLLC wants misconfigurations fixed without waiting for a human, without a responder surprising production.

## Options
|  | A. Alert only everywhere | B. AUTOACTION everywhere | C. AUTOACTION in sandbox, security zone in workloads (chosen) |
|---|---|---|---|
| Time to fix | Human speed | Minutes | Minutes / never created |
| Risk of breaking prod | None | A responder changes prod | None: prod refuses at create |

## Decision
**C.** Workloads can't be made insecure in the first place; sandbox mistakes are fixed automatically.

## Consequences
- Some legitimate requests are refused in workloads (e.g. a public subnet); they need a design change, not an exception.
- Detection takes ~15 minutes, so a public bucket is exposed for that window.

Threats this addresses: [threat notes](threat-notes.md).
