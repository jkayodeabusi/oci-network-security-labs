# OCI-SEC.05 · Cloud Guard, security zones and vulnerability scanning: architecture

```mermaid
flowchart LR
  subgraph g0["Tenancy (home region)"]
    subgraph g1["oci-sec-sandbox"]
      bucket["Sandbox bucket<br/>made public by mistake"]
    end
    subgraph g2["oci-sec-workloads"]
      zone["oci-sec-workloads-zone<br/>Maximum Security"]
      pubsub["Public subnet / Oracle-key bucket<br/>rejected"]
      srv["Instances"]
    end
    cg["Cloud Guard<br/>22 service statements"]
    detector["oci-sec-config-detector<br/>BUCKET_IS_PUBLIC → CRITICAL"]
    responder["oci-sec-responder<br/>MAKE_BUCKET_PRIVATE · AUTOACTION"]
    problem["Problem: Bucket is public<br/>CRITICAL"]
    vss["oci-sec-host-scan<br/>weekly · Sunday"]
    vsst["Scan results<br/>ports, CVEs, CIS"]
  end
  cg --> detector
  bucket -- "config change" --> detector
  detector -- "CRITICAL" --> problem
  problem -- "AUTOACTION" --> responder
  responder -. "make private" .-> bucket
  pubsub -- "✗ zone violation" --> zone
  vss -- "scan" --> srv
  srv --> vsst
```

## Trust boundaries

1. **Sandbox:** detect and auto-fix.
2. **Workloads:** prevented by the security zone.

## Optional and paid parts (switches default off)

- `enable_security_zone`, `enable_vss`.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.05-cloud-guard-posture/architecture/solution-report.html).
