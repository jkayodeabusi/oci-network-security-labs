# OCI-SEC.09 · Data classification, masking and retention: architecture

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

## Trust boundaries

1. **Free mode:** public endpoint limited to client_cidrs with mTLS.
2. **Paid mode:** private endpoint, NSG db, customer key, Database Vault.

## Optional and paid parts (switches default off)

- `adb_mode = paid_private` (⚠ 2 ECPU minimum).
- `enable_data_safe`, `enable_discovery`.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.09-data-classification/architecture/solution-report.html).
