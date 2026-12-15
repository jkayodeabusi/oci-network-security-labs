# OCI-SEC.01: threat notes

A short STRIDE pass on the landing zone: the boundaries every later project relies on. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Elevation of privilege:** grants cascade | A security-admin grant on a parent compartment covers network, workloads and sandbox | Four sibling compartments; each group's policy names one compartment by OCID (review S1) | Conditions on sensitive verbs (OCI-SEC.03) |
| **Elevation of privilege:** standing admins | An admin account phished months after its owner changed role | Five groups with 0 members; break-glass empty | MFA, short sessions and access reviews (OCI-SEC.07) |
| **Repudiation:** audit lost | Events older than the audit service's retention are needed for an investigation | Connector exports _Audit_Include_Subcompartment to oci-sec-audit-logs/audit/ (review S5); kept 365 days | Retention rule (OCI-SEC.09) |
| **Tampering:** audit archive edited or deleted | An insider deletes the objects that show their change | Bucket written only by the connector; versioning off so a retention rule can be added (review S3) | audit_retention_days = 365 (OCI-SEC.09) |
| **Information disclosure:** audit archive public | Someone flips the bucket to public | NoPublicAccess | Cloud Guard auto-fix (OCI-SEC.05) |
| **Spoofing** | A shared admin account | Groups, not shared users | Federation with the corporate IdP (OCI-SEC.03) |

Design decision: [ADR-001](adr-001-sibling-compartments.md). Full picture: [solution report](solution-report.md).
