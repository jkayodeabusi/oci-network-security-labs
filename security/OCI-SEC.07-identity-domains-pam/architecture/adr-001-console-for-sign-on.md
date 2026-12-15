# ADR-001: Sign-on settings by hand, Terraform read-only

**Status:** accepted · **Project:** OCI-SEC.07 · **Date:** 2026-12-15

## Context
MFA, session and sign-on settings decide whether anyone can sign in, including the operator.

## Options
|  | A. Terraform manages sign-on | B. Console by hand + read-only Terraform (chosen) |
|---|---|---|
| Lockout risk from one bad apply | High | Low: second session kept open |
| Repeatable | Yes | Console guide steps 7.2–7.4 |
| Evidence | State | Scripts and terraform output |

## Decision
**B.** Oracle warns a wrong sign-on policy can lock out every administrator.

## Consequences
- Drift in these settings isn't caught by Terraform; the access review is the check.

Threats this addresses: [threat notes](threat-notes.md).
