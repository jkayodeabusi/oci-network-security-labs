# OCI-SEC.10 · Threat hunting and incident response: architecture

```mermaid
flowchart LR
  subgraph g0["Tenancy"]
    policy["Changed policy"]
    audit["Audit"]
    events["oci-sec-iam-policy-changes<br/>OCI-SEC.06"]
    topic["oci-sec-security-alerts<br/>email + webhook"]
    responder["Responder"]
    hunt["queries/<br/>5 hunts"]
    contain["contain-user.sh<br/>dry run → --apply"]
    collect["collect-evidence.sh<br/>JSON + SHA-256"]
    evidence["oci-sec-incident-{id}<br/>retention 7 years · not locked"]
    recover["Re-apply OCI-SEC.01<br/>+ MFA, network source"]
  end
  attacker["john.smith (stolen key)<br/>unknown IP"]
  attacker -- "change" --> policy
  policy --> audit
  audit --> events
  events --> topic
  topic --> responder
  responder -- "detect" --> hunt
  hunt -- "contain" --> contain
  contain -- "investigate" --> collect
  collect -- "preserve" --> evidence
  evidence -- "recover" --> recover
```

## Trust boundaries

1. **Evidence:** private bucket with retention.

## Optional and paid parts (switches default off)

- Webhook subscription; Logging Analytics from OCI-SEC.06 for the saved searches.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.10-threat-hunting-ir/architecture/solution-report.html).
