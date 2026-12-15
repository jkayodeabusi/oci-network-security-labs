# OCI-NET.08: threat notes

A short STRIDE pass on private endpoints and hybrid DNS. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Information disclosure:** Object Storage over the public endpoint | App servers upload reports through NAT | Object Storage private endpoint in the app subnet; NSG endpoints admits 443 from 10.0/16 | Bucket policies that require the private endpoint |
| **Information disclosure:** a public database | ADB reachable from the internet with a leaked password | Private ADB: private endpoint only, NSG db, no public access | Data Safe assessment (OCI-SEC.09) |
| **Spoofing:** DNS forwarding hijacked | On-prem DNS answers corp.example.local with an attacker's IP | Only names matching the forwarding rule go on-prem, over the VPN | DNSSEC or split-horizon controls on-prem |
| **Tampering:** the forwarder used as an open resolver | Anyone in the VCN uses 10.0.1.53 for arbitrary lookups | NSG endpoints limits 53 to 10.0.0.0/16 | Query logging (OCI-NET.09) |

Design decision: [ADR-001](adr-001-private-endpoint-vs-sgw.md). Full picture: [solution report](solution-report.md).
