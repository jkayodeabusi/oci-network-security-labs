# OCI-SEC.02: threat notes

A short STRIDE pass on the hub-and-spoke web estate. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Tampering:** OWASP attacks | SQL injection in ?id= | WAF protection rules (LFI, RCE, PHP, XSS, SQLi) → 403 | Tuned rules and logging per rule key |
| **Denial of service:** floods | 1100 requests a minute from one IP | Rate limit: 1000 req/60 s/IP → 429 for 300 s | DDoS protection at the edge |
| **Elevation of privilege:** lateral movement | A compromised web server connects to the database | NSG db admits 1521 only from NSG app; spoke reachable only through the hub router | ZPR (OCI-SEC.08) |
| **Spoofing:** stolen SSH keys used from anywhere | A leaked key used from a café | No public IPs; Bastion only, client CIDR = one /32; ssh_from_bastion NSG rules | MFA for console users (OCI-SEC.07) |
| **Information disclosure:** spoke egress | App tier exfiltrates via its own gateway | Spoke has no gateways; its only route is 0/0 → DRG → hub | Network Firewall in the hub (OCI-NET.04) |
| **Repudiation** | "That request never hit us" | WAF logs (enable in console), LB and Bastion session records | SIEM feed (OCI-SEC.06) |

Design decision: [ADR-001](adr-001-bastion-only-admin.md). Full picture: [solution report](solution-report.md).
