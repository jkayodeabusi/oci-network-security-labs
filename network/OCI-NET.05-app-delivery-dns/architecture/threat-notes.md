# OCI-NET.05: threat notes

A short STRIDE pass on application delivery and DNS. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Information disclosure:** plain HTTP or weak TLS | A login page over HTTP, or a TLS 1.0 downgrade | :80 only redirects (301); the HTTPS listener uses oci-tls-12-13-wider-ssl-cipher-suite-v1 | Certificates from Certificates service instead of self-signed |
| **Information disclosure:** internal names leak | db.internal.example.com resolves from the internet and maps the estate | The zone is in a private view attached to this VCN's resolver only | Hybrid forwarding for on-prem callers (OCI-NET.08) |
| **Spoofing:** DNS responses forged | Cache poisoning of www | DNSSEC on the public zone (needs a domain you own) | Registrar DS records |
| **Repudiation:** client IPs lost | The DB audit shows only the NLB's address | NLB preserves the source IP | Database auditing (OCI-SEC.09) |
| **Denial of service:** primary region fails | The app backend stops | Health check + FAILOVER steering answer the secondary address | A real DR load balancer (OCI-NET.07) |
| **Elevation of privilege:** health-check path abused | NSG db opened wide so NLB checks pass | A narrow rule: 1521 from the db subnet only, where the NLB sits | ZPR allow for the NLB subnet (OCI-NET.04) |

Design decision: [ADR-001](adr-001-nlb-preserve-source.md). Full picture: [solution report](solution-report.md).
