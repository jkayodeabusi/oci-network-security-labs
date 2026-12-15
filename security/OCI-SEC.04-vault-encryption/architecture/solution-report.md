# OCI-SEC.04 · Vault and data encryption

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.04-vault-encryption/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | AgbabuLLC's regulators want customer data encrypted with keys the company controls, database passwords no human ever types, and proof that destroying a key destroys the data. |
| **What must stay true** | HSM-protected master key on the audit bucket; vault-generated secret never in Terraform state; crypto-shred demo stops at disable. |
| **Portfolio** | Security · project 4 of 10 |

---

## 1. The business scenario

The regulator's questionnaire asks who holds the keys, who knows the database password, and what happens to data when a key is destroyed. This project answers each with something you can show: a customer-managed key on the audit bucket, a password the vault generates and rotates, and a bucket whose object becomes unreadable the moment its key is disabled.

## 2. The journey, step by step

1. The vault is created in oci-sec-security.
2. The HSM master key is created and storage services are allowed to use it.
3. OCI-SEC.01 is re-applied with the key OCID; the audit bucket now shows oci-sec-master-key.
4. The vault generates app-db-password. Instances read it with their own identity; terraform state shows no content.
5. The script reads an object, disables the shred key, and reads again: the second read fails.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["oci-sec-security"]
    subgraph g1["oci-sec-vault (DEFAULT)"]
      vault["oci-sec-vault<br/>DEFAULT type"]
      mkey["oci-sec-master-key<br/>AES-256 · HSM"]
      skey["oci-sec-shred-demo-key<br/>disable to shred"]
      secret["app-db-password<br/>generated · 90-day expiry"]
    end
    svcpol["Key service policy<br/>objectstorage + blockstorage use keys"]
    auditb["oci-sec-audit-logs<br/>OCI-SEC.01 · now your key"]
    shredb["oci-sec-crypto-shred-demo<br/>encrypted with shred key"]
    script["crypto-shred.sh<br/>read → disable → read fails"]
  end
  subgraph g2["oci-sec-workloads"]
    instance["Workload instance<br/>instance principal (OCI-SEC.03)"]
    adb["Databases<br/>use the secret"]
  end
  vault --> mkey
  mkey --> svcpol
  mkey -- "encrypts" --> auditb
  vault -- "generates" --> secret
  instance -- "read secret-bundle" --> secret
  instance -- "connect" --> adb
  skey -- "encrypts" --> shredb
  script -. "disable" .-> skey
  script -. "read fails" .-> shredb
```

Colours in the interactive version: **Protected data** (Master key → audit bucket; vault-generated secret → workloads by instance principal.), **Key control** (The vault holds keys; a service policy lets storage services use them.), **Crypto-shredding** (Disable the shred key and the object in its bucket can't be read.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| oci-sec-vault | Holds keys and secrets | — | DEFAULT vault (no vault-hour charge); VIRTUAL_PRIVATE is a paid option |
| oci-sec-master-key | Customer-managed key for AgbabuLLC's data | — | protection_mode = HSM |
| oci-sec-shred-demo-key | — | — | — |
| app-db-password | Database password no human types | Reuse of earlier versions | Vault-generated (DBPASSWORD template, 24 chars); no content in Terraform state |
| Key service policy | Lets Object Storage and Block Volume use keys in oci-sec-security | — | — |
| oci-sec-audit-logs | The audit archive, encrypted with your key | — | OCI-SEC.01 audit_bucket_kms_key_id = master_key_id |
| oci-sec-crypto-shred-demo | — | — | — |
| crypto-shred.sh | Proves that disabling a key makes data unreadable | — | Stops at disable (reversible); never schedules deletion |
| Workload instance | — | — | — |
| Databases | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Vault and master key | DEFAULT vault, HSM AES-256 key, service policy; re-apply OCI-SEC.01 with the key | Audit bucket on a customer-managed key |
| 2 · Generated secret | app-db-password from the DBPASSWORD template, 90-day expiry, no reuse | A password nobody typed |
| 3 · Crypto-shred demo | Shred key, encrypted bucket, scripts/crypto-shred.sh | Proof that key = data |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| 1 | Object storage → oci-sec-audit-logs → Encryption key | oci-sec-master-key | not run yet |
| 2 | terraform state show oci_vault_secret.db | No secret content in state | not run yet |
| 3 | secret-bundle get --auth instance_principal | The password, base64 | not run yet |
| 4 | ./scripts/crypto-shred.sh … | Read works, key disabled, read fails | not run yet |

## 7. Design rules

- The vault generates the password, so it never appears in tfvars or state.
- The shred script stops at disable, which can be undone; deletion is never scheduled.
- VIRTUAL_PRIVATE vaults bill per vault-hour until deletion completes; the lab uses DEFAULT.

---

Why it's built this way: [ADR-001](adr-001-default-vault-hsm-keys.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
