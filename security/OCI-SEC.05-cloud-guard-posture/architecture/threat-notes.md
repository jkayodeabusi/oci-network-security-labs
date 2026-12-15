# OCI-SEC.05: threat notes

A short STRIDE pass on posture management. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Information disclosure:** a bucket made public | A developer shares a file by making a sandbox bucket public | BUCKET_IS_PUBLIC at CRITICAL; MAKE_BUCKET_PRIVATE in AUTOACTION on the sandbox target | Extend auto-fix to more detectors |
| **Information disclosure:** public resources in production | A public subnet created in workloads | Maximum Security zone refuses it at create time | — |
| **Tampering:** unencrypted storage | A bucket with an Oracle-managed key in workloads | The zone requires a vault key | — |
| **Elevation of privilege:** vulnerable hosts | An unpatched CVE on a server | Weekly VSS host scans with CIS benchmark | Patch automation (OS Management Hub) |
| **Denial of service:** Cloud Guard turned off | Destroying this project disables Cloud Guard for the tenancy | manage_cloud_guard_enablement = false if someone else owns it | — |

Design decision: [ADR-001](adr-001-autoaction-in-sandbox-only.md). Full picture: [solution report](solution-report.md).
