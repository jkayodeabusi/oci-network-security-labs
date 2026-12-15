# ADR-001: NSGs for the tiers, security lists only as a narrow baseline

**Status:** accepted · **Project:** OCI-NET.01 · **Date:** 2026-12-15

## Context
AgbabuLLC's three prod tiers must each talk only to the next. OCI offers two firewalls on a VNIC: security lists (per subnet) and network security groups (per VNIC). Both are evaluated together, and a packet is allowed if **either** allows it.

## Options
|  | A. Security lists per subnet | B. NSGs per tier (chosen) |
|---|---|---|
| Rule source | CIDR blocks | Another NSG (e.g. db admits *NSG app*) |
| Follows the workload if it moves subnet | No | Yes |
| Risk of a broad internal rule | High: a 10.0.0.0/16 allow opens every tier | Low: rules name tiers, not ranges |
| Shown in Path Analyzer verdicts | Yes | Yes |

## Decision
**B.** Tier rules live in NSGs that name each other. Security lists stay narrow: they replace the default list (review X6) and carry no broad internal allow, because any list rule is added to the NSG rules and would quietly undo the tiers.

## Consequences
- Anyone adding a security-list rule has to know it widens every VNIC in that subnet. The README says so.
- NSG rules that name NSGs keep working when instances are replaced or re-addressed.
- ZPR (OCI-NET.04) adds a third layer that names workloads by attribute; NSGs stay as the first one.

Threats this addresses: [threat notes](threat-notes.md).
