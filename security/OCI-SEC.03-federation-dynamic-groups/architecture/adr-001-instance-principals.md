# ADR-001: Instance principals with name-scoped policies, not API keys

**Status:** accepted · **Project:** OCI-SEC.03 · **Date:** 2026-12-15

## Context
Servers and functions need to read secrets and stop instances without credentials on disk.

## Options
|  | A. API key per server | B. Dynamic group, broad policy | C. Dynamic group + name condition (chosen) |
|---|---|---|---|
| Credentials on disk | Yes | No | No |
| Rotation | Manual | Automatic | Automatic |
| Blast radius | The key's user | Every secret | app-* secrets only |

## Decision
**C.** `read secret-bundles … where target.secret.name = /app-*/`; IR functions get only stop-instance and NSG edits.

## Consequences
- Secret naming becomes a security control: an app-* name grants access.
- Every instance in oci-sec-workloads matches; separate compartments or tags if apps need different rights.

Threats this addresses: [threat notes](threat-notes.md).
