# OCI-NET.03: threat notes

A short STRIDE pass on hub-and-spoke transit: what one inspection point protects, and what it creates. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Elevation of privilege:** spoke-to-spoke lateral movement | Malware in spoke-a scans spoke-b | Spokes have one route (0/0 → DRG); the from-spokes table sends everything to the hub next hop | Firewall policy with IDS at that next hop (OCI-NET.04) |
| **Information disclosure:** a spoke goes straight to the internet | A team adds its own NAT gateway | No gateways in the spokes; egress only through the hub NAT, after the router | Security zone refuses internet gateways in workloads (OCI-SEC.05) |
| **Tampering:** the bypass | Someone points a spoke at another spoke's attachment | DRG tables, not VCN tables, decide transit; replies return through the NAT return table to the same router | Alerts on DRG and route table changes (OCI-SEC.06) |
| **Denial of service:** the single next hop | The router VM stops, and every spoke loses connectivity | Deliberate and tested: the break-it drill shows both paths go unreachable | A managed, highly available Network Firewall (OCI-NET.04) |
| **Repudiation** | "That traffic never crossed the hub" | Path Analyzer hop lists name the router | Flow log on the hub fw subnet (OCI-NET.09) |

Design decision: [ADR-001](adr-001-private-ip-next-hop.md). Full picture: [solution report](solution-report.md).
