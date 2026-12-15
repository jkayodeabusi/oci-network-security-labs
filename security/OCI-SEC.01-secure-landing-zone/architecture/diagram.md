# OCI-SEC.01 · Secure landing zone: architecture

```mermaid
flowchart LR
  subgraph g0["Tenancy · root compartment (home region)"]
    subgraph g1["oci-sec-security"]
      connector["oci-sec-audit-connector"]
      bucket["oci-sec-audit-logs<br/>NoPublicAccess · versioning off"]
      lifecycle["Lifecycle rules<br/>archive 90 d · delete 365 d"]
      svcpol["Service policies<br/>objectstorage + connector"]
      secc["vault, keys, Cloud Guard<br/>later projects"]
    end
    subgraph g2["oci-sec-network"]
      netc["network<br/>VCNs, DRG, LB, DNS"]
    end
    subgraph g3["oci-sec-workloads"]
      wlc["workloads<br/>security zone in .05"]
    end
    subgraph g4["oci-sec-sandbox"]
      sbc["sandbox<br/>no prod data"]
    end
    groups["5 admin groups<br/>0 members each"]
    policies["5 group policies<br/>root · by compartment OCID"]
    breakglass["break-glass<br/>manage all · 0 members"]
    tags["oci-sec-tags<br/>Environment · Owner · ManagedBy"]
    audit["Audit service<br/>_Audit_Include_Subcompartment"]
  end
  groups -- "one each" --> policies
  groups -- "includes" --> breakglass
  policies -- "network-admins" --> netc
  policies -- "workload-admins" --> wlc
  policies -- "security-admins" --> secc
  audit -- "every API call" --> connector
  connector -- "audit/" --> bucket
  bucket --> lifecycle
  svcpol -.-> lifecycle
```

## Trust boundaries

1. **Compartments:** each admin group's policy reaches one compartment.
2. **Audit:** the bucket is NoPublicAccess and written only by the connector.

## Optional and paid parts (switches default off)

- `audit_bucket_kms_key_id` (OCI-SEC.04), `audit_retention_days` (OCI-SEC.09); never set `audit_retention_lock_time` in a lab.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.01-secure-landing-zone/architecture/solution-report.html).
