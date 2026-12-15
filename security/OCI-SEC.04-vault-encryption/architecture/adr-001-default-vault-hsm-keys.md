# ADR-001: A DEFAULT vault with HSM keys, not a dedicated vault

**Status:** accepted · **Project:** OCI-SEC.04 · **Date:** 2026-12-15

## Context
Regulators want customer-controlled, hardware-protected keys. A dedicated (VIRTUAL_PRIVATE) vault adds a partition.

## Options
|  | A. Oracle-managed keys | B. DEFAULT vault + HSM key (chosen) | C. VIRTUAL_PRIVATE vault |
|---|---|---|---|
| Customer controls the key | No | Yes | Yes |
| HSM protected | Oracle's | Yes (shared HSM) | Yes (dedicated partition) |
| Cost | None | Key versions beyond a free allowance | ⚠ Per vault-hour until deletion completes |

## Decision
**B.** It meets 'keys the company controls' without the dedicated partition's hourly charge.

## Consequences
- If a regulator demands isolation, switch to C and re-encrypt; budget for the deletion wait.
- Prices weren't confirmed; check Oracle's Security pricing page.

Threats this addresses: [threat notes](threat-notes.md).
