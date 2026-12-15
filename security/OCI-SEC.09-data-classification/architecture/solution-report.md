# OCI-SEC.09 · Data classification, masking and retention

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.09-data-classification/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | AgbabuLLC holds HR data. It needs to know where every sensitive column is, give developers masked copies, and keep its audit trail tamper-proof. |
| **What must stay true** | Weekly security assessment; a sensitive data model over AGBABULLC_HR; a masking policy applied only to clones; a one-year retention rule on the audit bucket. |
| **Portfolio** | Security · project 9 of 10 |

---

## 1. The business scenario

Names, national IDs, salaries, bank and card numbers sit in one HR schema, and developers keep asking for production copies. Data Safe finds every sensitive column, builds a masking policy from them, and masks a clone, never the source. The audit bucket gets a retention rule so nobody can delete evidence early. A free mode runs it all on an Always Free ADB.

## 2. The journey, step by step

1. Run sql/01-seed.sql as ADMIN to load synthetic HR data.
2. Data Safe registers the database and runs the weekly security assessment.
3. With enable_discovery on, the model finds email, phone, date of birth, national ID, salary, bank account and card number.
4. The masking policy gets a format for each column found.
5. Masking runs against a clone, never the source. Developers get the clone.
6. Trying to delete an audit object is refused by the retention rule.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["oci-sec-sandbox (always_free mode)"]
    seed["sql/01-seed.sql<br/>synthetic HR data"]
    adbfree["oci-sec-adb<br/>Always Free · mTLS · client_cidrs"]
  end
  subgraph g1["oci-sec-workloads (paid_private mode)"]
    adbpaid["oci-sec-adb (paid)<br/>private endpoint · ⚠ 2 ECPU"]
    dbvault["Database Vault realm<br/>sql/02 · paid only"]
  end
  subgraph g2["oci-sec-security"]
    key["oci-sec-master-key<br/>OCI-SEC.04 (paid mode)"]
    auditb["oci-sec-audit-logs<br/>retention 365 d · not locked"]
  end
  datasafe["Data Safe<br/>oci-sec-adb-target"]
  assess["Security assessment<br/>weekly"]
  sdm["oci-sec-hr-sdm<br/>schema AGBABULLC_HR · no sample values"]
  mask["oci-sec-hr-masking<br/>format per column"]
  clone["ADB clone<br/>masked copy for developers"]
  seed -- "as ADMIN" --> adbfree
  adbfree -- "register" --> datasafe
  adbpaid -. "private endpoint" .-> datasafe
  datasafe --> assess
  datasafe -- "discover" --> sdm
  sdm --> mask
  mask -- "mask the clone" --> clone
  key -. "encrypts (paid)" .-> adbpaid
  dbvault -- "realm" --> adbpaid
```

Colours in the interactive version: **Classify and mask** (Seed → ADB → Data Safe → sensitive data model → masking policy → clone.), **Assess** (A weekly security assessment of the database.), **Tamper-proof** (Retention on the audit bucket; Database Vault realm in paid mode.), **Keys** (Paid mode encrypts the ADB with the OCI-SEC.04 master key.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| sql/01-seed.sql | — | — | — |
| oci-sec-adb | The HR database in free mode | — | Public endpoint allowed only from client_cidrs; Oracle-managed key |
| oci-sec-adb (paid) | The HR database in paid mode | — | Private endpoint in oci-sec-spoke-db, NSG db, OCI-SEC.04 master key |
| Database Vault realm | Blocks even ADMIN from HR data | SELECT * FROM agbabullc_hr.employees as ADMIN (ORA-01031) | — |
| Data Safe | Registers the ADB as a target | — | Public connection in free mode; Data Safe private endpoint in paid mode |
| Security assessment | Users, privileges, encryption, auditing | — | — |
| oci-sec-hr-sdm | Finds sensitive columns | — | enable_discovery = true after seeding |
| oci-sec-hr-masking | Built from every column the model found | — | — |
| ADB clone | The only database masking runs against | Masking production by mistake | — |
| oci-sec-master-key | — | — | — |
| oci-sec-audit-logs | Tamper-proof audit trail | Deleting audit objects early | OCI-SEC.01 audit_retention_days = 365; lock left null |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · ADB and Data Safe | ADB (free or paid), Data Safe enablement, target, weekly assessment | A registered database with a risk report |
| 2 · Discover and mask | Seed, then enable_discovery: sensitive data model and masking policy | Every sensitive column found |
| 3 · Retention and realm | OCI-SEC.01 audit_retention_days = 365; sql/02 in paid mode | Evidence nobody can delete early |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| 1 | Data Safe → Security assessment | Report with risk levels | not run yet |
| 2 | Data Safe → Data discovery → oci-sec-hr-sdm | Seven sensitive column types | not run yet |
| 3 | Data Safe → Data masking → oci-sec-hr-masking | A format per column | not run yet |
| 4 | Delete an audit/ object | Refused: retention rule | not run yet |
| 5 | (paid) sql/02, then SELECT as ADMIN | ORA-01031 / realm violation | not run yet |

## 7. Design rules

- Sample-value collection is off, so the model stores no real data.
- Masking only ever runs against a clone.
- The retention rule isn't locked; a locked rule can't be removed by anyone.
- Paid mode puts the ADB inside the Maximum Security zone, so it needs a private endpoint and a vault key.

---

Why it's built this way: [ADR-001](adr-001-free-and-paid-modes.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
