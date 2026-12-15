# OCI-NET.06: threat notes

Threat notes for a troubleshooting project: the risks are in the evidence itself. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Repudiation:** "the network dropped it" | An outage blamed on the network with no proof either way | Flow logs (category all) on every prod subnet; five saved Path Analyzer tests | Scheduled re-runs and alarms (OCI-NET.09) |
| **Information disclosure:** the flow logs | Logs show which hosts talk to the database, useful to an attacker | Logs sit in one log group, oci-net-flow-logs, readable only by those granted it | Archive with access controls (OCI-SEC.06) |
| **Tampering:** evidence deleted | Someone deletes the log group after an incident | Audit records the deletion | Archive to a bucket with retention (OCI-SEC.06, OCI-SEC.09) |
| **Denial of service:** misdiagnosis | Drills 4 and 5 look like network faults but aren't | The drills teach that a green Path Analyzer and clean flow logs mean 'look up the stack' | Application monitoring, out of scope |

Design decision: [ADR-001](adr-001-config-plus-traffic-evidence.md). Full picture: [solution report](solution-report.md).
