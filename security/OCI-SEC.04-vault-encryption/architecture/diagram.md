# OCI-SEC.04 · Vault and data encryption: architecture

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

## Trust boundaries

1. **Keys:** used by storage services through the service policy; managed only by security admins (OCI-SEC.01).

## Optional and paid parts (switches default off)

- `enable_shred_demo`.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.04-vault-encryption/architecture/solution-report.html).
