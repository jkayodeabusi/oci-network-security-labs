# OCI-SEC.06 · Security operations: logging, alerting, SIEM feed: architecture

```mermaid
flowchart LR
  subgraph g0["Tenancy · root compartment (home region)"]
    subgraph g1["oci-sec-spoke-vcn (OCI-SEC.02)"]
      flow["Flow logs app + db<br/>oci-sec-security-logs · 90 d"]
    end
    changes["Admin changes<br/>policy, group, IdP, key, network"]
    audit["Audit<br/>_Audit (root)"]
    events["5 Events rules<br/>CIS OCI 4.x"]
    rootconn["oci-sec-root-write-alerts<br/>POST/PUT/PATCH/DELETE in root"]
    topic["oci-sec-security-alerts<br/>home region"]
    soc["SOC<br/>email within 1–3 min"]
    archive["oci-sec-flow-archive<br/>connector"]
    bucket["oci-sec-audit-logs/logs/<br/>next to audit/ (OCI-SEC.01)"]
    la["oci-sec-soc<br/>Logging Analytics · optional"]
  end
  changes -- "API calls" --> audit
  audit -- "matching event types" --> events
  audit --> rootconn
  events --> topic
  rootconn --> topic
  topic -- "email" --> soc
  flow --> archive
  archive -- "logs/" --> bucket
  bucket -. "audit + flow (optional)" .-> la
```

## Trust boundaries

1. This project adds detection; the controls are OCI-SEC.01–05's.

## Optional and paid parts (switches default off)

- `enable_logging_analytics`.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.06-security-operations/architecture/solution-report.html).
