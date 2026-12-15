# OCI-SEC.06: threat notes

A short STRIDE pass on security operations. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Elevation of privilege:** a policy change goes unnoticed | An attacker adds themselves to an admin group | Events rules for policy, group, IdP, key and network changes → topic → email | Response playbook (OCI-SEC.10) |
| **Tampering:** writes in root | A policy created in root to avoid compartment-level review | oci-sec-root-write-alerts connector on POST/PUT/PATCH/DELETE in root | — |
| **Repudiation:** flow evidence lost | Logs expire before an investigation starts | Flow logs 90 days in Logging, archived under logs/ in the audit bucket | Retention rule (OCI-SEC.09) |
| **Denial of service:** alert fatigue | Rules too broad, so emails are ignored | Five targeted CIS rules | Tuning and routing by severity |

Design decision: [ADR-001](adr-001-events-plus-connector.md). Full picture: [solution report](solution-report.md).
