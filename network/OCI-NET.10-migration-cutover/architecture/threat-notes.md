# OCI-NET.10: threat notes

A short STRIDE pass on cutover night. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Denial of service:** a bad cutover | OCI backends fail after www moves | Four gate alarms; cutover-check.sh says NO-GO; rollback is one apply | Automated rollback, deliberately not done |
| **Information disclosure:** sync over the internet | Data copied to OCI over public endpoints | Temporary IPSec tunnel with its own CPE (review N25), static route 192.168.50.0/24 only | FastConnect (OCI-NET.02) |
| **Elevation of privilege:** temporary access stays forever | The migration tunnel is still up a year later | Temporary and RemoveAfter tags; resource query after T+7 | Tag-based budget alerts |
| **Tampering:** DNS changed outside the plan | Someone edits www by hand during cutover | www_override_ip and www_ttl are the only levers, in Terraform | Alerts on DNS changes (OCI-SEC.06) |
| **Spoofing:** stale DNS caches | Clients keep the old IP for hours | TTL lowered to 60 a week ahead | Monitoring real client traffic |

Design decision: [ADR-001](adr-001-dns-switch-with-gates.md). Full picture: [solution report](solution-report.md).
