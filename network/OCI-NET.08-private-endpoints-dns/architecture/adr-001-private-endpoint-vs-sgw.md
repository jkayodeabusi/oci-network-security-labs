# ADR-001: An Object Storage private endpoint, not only the service gateway

**Status:** accepted · **Project:** OCI-NET.08 · **Date:** 2026-12-15

## Context
Auditors asked that bucket traffic stay on private IPs inside the VCN.

## Options
|  | A. Service gateway only | B. Private endpoint (chosen) |
|---|---|---|
| Traffic off the internet | Yes (Oracle Services Network) | Yes |
| A private IP inside the VCN | No | Yes |
| NSG on the path | No | Yes (NSG endpoints) |
| Name changes for clients | None | Clients use the ocinetpe-… name |

## Decision
**B**, keeping the service gateway for everything else. The public Object Storage name is untouched.

## Consequences
- Clients must use the private endpoint's name to use it.
- On-prem callers resolve it through the forwarder once OCI-NET.05 attaches the rules.

Threats this addresses: [threat notes](threat-notes.md).
