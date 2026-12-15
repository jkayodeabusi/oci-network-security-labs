# ADR-001: Two modes: Always Free for learning, private paid for production

**Status:** accepted · **Project:** OCI-SEC.09 · **Date:** 2026-12-15

## Context
Data Safe, masking and assessments work on Always Free ADB, but the Maximum Security zone needs a private, customer-keyed database.

## Options
|  | always_free (default) | paid_private |
|---|---|---|
| Compartment | oci-sec-sandbox | oci-sec-workloads (security zone) |
| Network | Public, client_cidrs + mTLS | Private endpoint, NSG db |
| Key | Oracle-managed | OCI-SEC.04 master key |
| Database Vault | No | Yes |
| Cost | $0 | ⚠ 2 ECPU minimum |

## Decision
**Both, behind `adb_mode`.** The free mode teaches the workflow; the paid mode is the production pattern.

## Consequences
- Masking always runs against a clone.
- The retention rule is not locked in the lab.

Threats this addresses: [threat notes](threat-notes.md).
