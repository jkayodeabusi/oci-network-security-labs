# OCI-NET.01: threat notes

A short STRIDE pass on the VCN foundation: what the segmentation stops, and what it leaves to later projects. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Information disclosure:** a tier reached from the wrong tier | A compromised web server connects straight to the database on 1521 | NSG db admits 1521 only from NSG app; the db subnet uses the isolated route table (no internet, no NAT) | ZPR as a second, identity-based layer (OCI-NET.04) |
| **Information disclosure:** prod reached from non-prod | A test box in non-prod scans the prod VCN through the shared DRG | Both VCN attachments use the isolated-vcns DRG table, which imports on-prem routes only, so prod and non-prod have no route to each other | Transit inspection in a hub (OCI-NET.03) |
| **Elevation of privilege:** the default security list | SSH from 0.0.0.0/0 left open by the VCN's default list | Explicit security lists replace the default (review X6); no broad internal rule, because lists and NSGs are a union | Bastion-only admin access (OCI-SEC.02) |
| **Information disclosure:** data leaves over the internet | App code posts customer data to an outside server through the NAT gateway | Only web has a public route; app egresses through NAT, db through nothing; Oracle services through the service gateway | Egress inspection with Network Firewall (OCI-NET.04) |
| **Tampering:** routes or rules changed quietly | Someone adds 0/0 → IGW to private-rt | Terraform drift shows the change; OCI-SEC.06 alerts on route table, security list and NSG changes | Saved Path Analyzer re-runs (OCI-NET.09) |
| **Repudiation** | "Nothing changed on the network" | Audit records every API call | Flow logs as traffic evidence (OCI-NET.06) |
| **Denial of service** | A flood against the public web tier | Only 80/443 are open on the web NSG | WAF and rate limits (OCI-SEC.02), LB (OCI-NET.05) |

Design decision: [ADR-001](adr-001-nsgs-for-tiers.md). Full picture: [solution report](solution-report.md).
