# OCI-SEC.10: threat notes

A short STRIDE pass on the response itself. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Spoofing:** the attacker keeps another credential | Only the API key is deleted; an auth token still works | contain-user.sh removes every credential type and deactivates the user | — |
| **Tampering:** evidence changed | The timeline is edited later | JSON + SHA-256; evidence bucket with 7-year retention | Lock retention for a real incident |
| **Repudiation** | "It wasn't me" | collect-evidence.sh: every audit event by the principal in the window | Logging Analytics saved searches (OCI-SEC.06) |
| **Denial of service:** containment hits the wrong user | A typo deactivates an admin | Dry run by default; --apply only after reading the list | — |
| **Elevation of privilege:** the same hole reused | User re-enabled before the leak is understood | Recover only with MFA (OCI-SEC.07) and the network source (OCI-SEC.03) | Post-incident review |

Design decision: [ADR-001](adr-001-scripts-without-la.md). Full picture: [solution report](solution-report.md).
