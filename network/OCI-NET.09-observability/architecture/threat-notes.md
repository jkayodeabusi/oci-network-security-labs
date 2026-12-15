# OCI-NET.09: threat notes

Threat notes for observability: what can be missed, and what alerts can't do. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Denial of service:** silent outage | A tunnel goes down and nobody notices until customers call | TunnelState alarm with a 5-minute trigger delay, email to the NOC | Paging integration |
| **Denial of service:** dead backends | App backends fail behind the LB | Unhealthy-backend and 5xx alarms on LB and NLB | Synthetic user checks |
| **Repudiation:** transit unlogged | DRGs can't have flow logs (review N22) | Flow log on the hub fw subnet, which every transit flow crosses | SIEM feed (OCI-SEC.06) |
| **Tampering:** config drift unnoticed | Someone edits a route and a saved test's verdict changes | run-path-tests.sh re-runs every saved test daily (review N24) | CI job that fails on a changed verdict |
| **Information disclosure:** alert content | Emails expose internal names | Topic subscribers are the NOC only | Restricted chat channel via webhook (OCI-SEC.10) |

Design decision: [ADR-001](adr-001-metric-alarms-and-scripted-checks.md). Full picture: [solution report](solution-report.md).
