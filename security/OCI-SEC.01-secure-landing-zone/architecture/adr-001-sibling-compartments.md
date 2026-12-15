# ADR-001: Four sibling compartments instead of a nested chain

**Status:** accepted · **Project:** OCI-SEC.01 · **Date:** 2026-12-15

## Context
The source nested the compartments (security → network → workloads → sandbox). OCI policies inherit downward, so a grant on a parent applies to every child.

## Options
|  | A. Nested chain (source) | B. Siblings under one parent (chosen) |
|---|---|---|
| security-admins reach network/workloads/sandbox | Yes, by inheritance | No |
| Policy per group | Hard to scope | One compartment each, by OCID |
| Move under a parent compartment later | Re-plumb | parent_compartment_ocid |

## Decision
**B.** Policies name compartments by OCID so they stay correct under a parent.

## Consequences
- Cross-compartment needs (e.g. instances reading secrets) are explicit policies, which is the intent.
- Compartments delete slowly and only when empty; destroy the other projects first.

Threats this addresses: [threat notes](threat-notes.md).
