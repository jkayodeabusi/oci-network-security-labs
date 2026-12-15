# OCI-SEC.07: threat notes

A short STRIDE pass on privileged access. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Spoofing:** password-only admins | A phished admin password | MFA (TOTP, FIDO2, bypass codes); sign-on rule for admin groups | Phishing-resistant FIDO2 only |
| **Elevation of privilege:** hijacked sessions | An unattended console left signed in | Session 60 min; 15-minute re-auth for admins | — |
| **Elevation of privilege:** dormant admins | A leaver's admin account still active | dormant-admins.sh lists no sign-in for 90 days | Automated deactivation |
| **Repudiation:** who had access | Auditors ask who held admin last quarter | export-privileged-members.sh CSV; break-glass must be empty | Recurring scheduled export |
| **Denial of service:** lockout | A wrong sign-on policy locks every admin out | Console-only changes with a second session open; Terraform only reads | — |

Design decision: [ADR-001](adr-001-console-for-sign-on.md). Full picture: [solution report](solution-report.md).
