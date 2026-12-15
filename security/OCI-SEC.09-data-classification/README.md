# OCI-SEC.09 · Data classification, masking and retention

AgbabuLLC holds HR data: names, national IDs, salaries, bank and card numbers. It needs to know where every sensitive column is, and to give developers masked copies. It also has to keep its audit trail tamper-proof.

## Choose a mode

| | `always_free` (default) | `paid_private` |
|---|---|---|
| Where | `oci-sec-sandbox` (outside the security zone) | `oci-sec-workloads` (inside the Maximum Security zone) |
| Network | public endpoint, allowed only from `client_cidrs`, mTLS | **private endpoint** in `oci-sec-spoke-db`, NSG `oci-sec-nsg-db` |
| Encryption | Oracle-managed key | **OCI-SEC.04 master key** (dynamic group `oci-sec-adb` + key policy) |
| Data Safe connection | public | Data Safe private endpoint in the db subnet |
| Database Vault (sql/02) | not available | available |
| Cost | $0 | ⚠️ 2 ECPU minimum, per ECPU-hour + storage |

## What you build

- Autonomous Database `oci-sec-adb`.
- Data Safe enabled for the tenancy, with the ADB registered as `oci-sec-adb-target`.
- A weekly **security assessment** (users, privileges, encryption, auditing).
- After you seed data (`enable_discovery = true`):
  - sensitive data model `oci-sec-hr-sdm` over schema `AGBABULLC_HR`, with sample-value collection off;
  - masking policy `oci-sec-hr-masking`, built from every column the model found.
- [sql/01-seed.sql](sql/01-seed.sql): synthetic HR data. [sql/02-database-vault.sql](sql/02-database-vault.sql): a realm that blocks even ADMIN. [sql/03-rotate-admin.sql](sql/03-rotate-admin.sql).
- Audit-bucket retention is switched on in **OCI-SEC.01** (`audit_retention_days = 365`). It's **not locked**.

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.09-data-classification/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Two modes: Always Free for learning, private paid for production](architecture/adr-001-free-and-paid-modes.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-SEC.01, plus OCI-SEC.02 (spoke db subnet) and OCI-SEC.04 (key) for paid mode. Your public IP for `client_cidrs` in free mode.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # adb_mode, client_cidrs
terraform init && terraform apply
terraform output -raw admin_password       # for Database Actions; rotate after the lab
```

1. Console → Autonomous Database → `oci-sec-adb` → **Database actions → SQL** as ADMIN. Run `sql/01-seed.sql`.
2. `terraform apply -var enable_discovery=true`. Data Safe finds the sensitive columns.
3. Retention: in OCI-SEC.01 set `audit_retention_days = 365` and apply.

## Prove it

| Check | Expected |
|---|---|
| Data Safe → Security assessment → `oci-sec-adb-assessment` | report with risk levels per category |
| Data Safe → Data discovery → `oci-sec-hr-sdm` | columns found: email, phone, date of birth, national ID, salary, bank account, card number |
| Data Safe → Data masking → `oci-sec-hr-masking` | a masking format per column |
| Object storage → oci-sec-audit-logs → try to delete an `audit/` object | refused: retention rule |
| (paid mode) run sql/02, then `SELECT * FROM agbabullc_hr.employees` as ADMIN | ORA-01031 / realm violation |

To run the masking job, apply the policy to a **clone** of the database, never the source. Clone with **Autonomous Database → More actions → Create clone**, then **Data masking → Mask sensitive data** against the clone's target.

## Clean up

1. Remove the retention rule in OCI-SEC.01 (`audit_retention_days = 0`) if you want to empty the bucket later. That's possible only because the rule was never locked.
2. `terraform destroy` here. Data Safe stays enabled for the tenancy, which costs nothing.

## Fixes from the source document

- **S15/S21:** the source asks for an Always Free ADB that's public, in a Maximum Security zone, with a customer key. Those three can't all be true together. You get two modes that work.
- **S22:** the source says to lock retention at 90 days "to avoid being unable to delete the bucket". A locked rule can never be removed, and it still blocks deletion. Here the lock is off, and locking needs an explicit time (`audit_retention_lock_time`).
- **S23:** masking and Database Vault were promised without steps. The masking policy comes from the sensitive data model, and `sql/02` sets up Database Vault with `DBMS_CLOUD_MACADM`.
- The admin password is generated and stays in the Terraform state. `sql/03` rotates it after the lab.
