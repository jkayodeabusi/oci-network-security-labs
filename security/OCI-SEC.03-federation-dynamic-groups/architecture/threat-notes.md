# OCI-SEC.03: threat notes

A short STRIDE pass on identity: who and what can call OCI APIs, and from where. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Spoofing:** local passwords phished | Staff reuse an OCI password elsewhere | Federation with Keycloak; JIT users mapped to groups | MFA in the IdP and in the domain (OCI-SEC.07) |
| **Information disclosure:** API keys on disk | ~/.oci copied off a server | Instance principals via oci-sec-workload-instances; no keys | Workload identity for containers |
| **Elevation of privilege:** one identity reads every secret | A compromised server reads the payroll secret | Policy condition target.secret.name = /app-*/ | One dynamic group per app |
| **Spoofing:** automation credentials used from outside | An operator's API key used from a home network | oci-sec-api-operators' rights apply only from oci-sec-corp-network | Short-lived credentials |
| **Repudiation** | "I didn't make that call" | Audit records principal and source IP | Hunting queries (OCI-SEC.10) |

Design decision: [ADR-001](adr-001-instance-principals.md). Full picture: [solution report](solution-report.md).
