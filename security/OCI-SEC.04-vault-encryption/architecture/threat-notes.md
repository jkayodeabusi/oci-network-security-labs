# OCI-SEC.04: threat notes

A short STRIDE pass on keys and secrets. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Information disclosure:** data readable without AgbabuLLC's key | Storage read by someone with Oracle-managed key access | oci-sec-master-key (HSM) on the audit bucket; service policy lets storage use it | Key on every bucket and volume (security zone, OCI-SEC.05) |
| **Information disclosure:** a password in git or state | DB password committed in tfvars | Vault-generated secret (DBPASSWORD template); no content in Terraform state | Automatic rotation with the database |
| **Tampering:** key deleted | An insider schedules key deletion | Deletion needs security-admins; the shred script stops at disable | Alert on key deletion (OCI-SEC.06) |
| **Denial of service:** key disabled by mistake | Disabling the master key makes the audit bucket unreadable | Disable is reversible; demo uses a separate shred key | Change control on keys |
| **Elevation of privilege:** secret reuse | An old password version reused | Secret rules: 90-day expiry, no reuse | — |

Design decision: [ADR-001](adr-001-default-vault-hsm-keys.md). Full picture: [solution report](solution-report.md).
