# ADR-001: Allow-only ZPR policies, no explicit deny

**Status:** accepted · **Project:** OCI-SEC.08 · **Date:** 2026-12-15

## Context
With enforce mode, any flow not allowed by a ZPR policy is dropped.

## Options
|  | A. Allows + explicit deny (as in OCI-NET.04) | B. Allows only (chosen) |
|---|---|---|
| web → db blocked | Yes | Yes |
| Statements to maintain | More | Fewer |

## Decision
**B.** Four allows: web-tier, web-to-app, app-to-db, bastion-ssh. Absence is the deny.

## Consequences
- Every needed flow, including health checks and admin SSH, must have an allow.

Threats this addresses: [threat notes](threat-notes.md).
