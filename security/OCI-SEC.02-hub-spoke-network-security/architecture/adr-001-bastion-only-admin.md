# ADR-001: OCI Bastion as the only admin path

**Status:** accepted · **Project:** OCI-SEC.02 · **Date:** 2026-12-15

## Context
Admins need shells on app and db endpoints, which have no public IPs.

## Options
|  | A. Public jump host | B. VPN for admins | C. OCI Bastion managed SSH (chosen) |
|---|---|---|---|
| Public IP to defend | Yes | VPN endpoint | No |
| Per-session, time-limited | No | No | Yes |
| Restrict by source IP | Security list | VPN config | client_cidr_block_allow_list |
| Cost | A VM | Gateway | Free |

## Decision
**C**, allowed from `bastion_client_cidr` only, and only to the app and db NSGs on 22.

## Consequences
- Your public IP changes → update bastion_client_cidr and apply.
- Managed SSH needs the Bastion plugin on the instance's Cloud Agent.

Threats this addresses: [threat notes](threat-notes.md).
