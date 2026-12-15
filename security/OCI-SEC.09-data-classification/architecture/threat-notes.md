# OCI-SEC.09: threat notes

A short STRIDE pass on sensitive data. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Information disclosure:** unknown sensitive columns | Salaries in a column called notes | Data Safe sensitive data model over AGBABULLC_HR | Discovery on every schema |
| **Information disclosure:** production data in dev | A developer restores a prod copy | Masking policy applied to a clone, never the source | Automated masked refreshes |
| **Elevation of privilege:** DBA reads HR data | ADMIN runs SELECT on employees | Database Vault realm (paid mode) | — |
| **Tampering:** audit evidence deleted | An audit object deleted early | Retention rule 365 days on the audit bucket (not locked) | Lock it for production |
| **Information disclosure:** public database | Free-mode ADB reachable from anywhere | Allowed only from client_cidrs with mTLS; paid mode is private | Paid mode in production |

Design decision: [ADR-001](adr-001-free-and-paid-modes.md). Full picture: [solution report](solution-report.md).
