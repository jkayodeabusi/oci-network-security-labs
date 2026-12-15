# OCI-NET.07: threat notes

A short STRIDE pass on the cross-region DR link. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Elevation of privilege:** DR bypasses inspection | A DR workload reaches prod spokes directly over the RPC | from-rpc DRG table sends spoke-bound traffic to the hub attachment first | Firewall at the hub next hop (OCI-NET.04) |
| **Information disclosure:** replication over the internet | Data copied to Frankfurt through public endpoints | Remote peering over Oracle's backbone; DR hub egress through its own NAT only | Encryption in transit at the application layer |
| **Tampering:** route tables drift between regions | A new spoke CIDR isn't added to the DR side | One Terraform root manages both regions' tables | Saved Path Analyzer test re-run (OCI-NET.09) |
| **Denial of service:** the primary region fails | London is down | DR hub, DRG and RPC exist and are tested before they're needed | DNS failover to a DR load balancer (OCI-NET.05) |

Design decision: [ADR-001](adr-001-rpc-through-hub.md). Full picture: [solution report](solution-report.md).
