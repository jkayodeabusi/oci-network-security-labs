# ADR-001: Response scripts that work without Logging Analytics

**Status:** accepted · **Project:** OCI-SEC.10 · **Date:** 2026-12-15

## Context
Responders need to contain and investigate even where Logging Analytics isn't enabled or paid for.

## Options
|  | A. Logging Analytics only | B. CLI scripts (chosen) + optional queries |
|---|---|---|
| Works on a free tenancy | No | Yes |
| Hashes the evidence | No | Yes |
| Saved hunts | Yes | queries/ when LA is on |

## Decision
**B.** The scripts use the OCI CLI and jq; hunts are there for teams that have Logging Analytics.

## Consequences
- The scripts need the OCI CLI and jq on the responder's machine.

Threats this addresses: [threat notes](threat-notes.md).
