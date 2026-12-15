# OCI-NET.04: threat notes

A short STRIDE pass on the three layers: Network Firewall, Zero Trust Packet Routing and VTAP. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Elevation of privilege:** a mistaken NSG change opens the database | web is added to NSG db's sources | ZPR has no allow and an explicit deny for web → db; the break_open_db_nsg drill proves it | The same pattern across hub and spoke (OCI-SEC.08) |
| **Tampering:** known attacks between spokes | A path-traversal request from spoke-a to spoke-b | Firewall rule inspect-spoke-to-spoke-apps with IDS; threat log entry | Tuned IPS policies and decryption, out of scope |
| **Information disclosure:** unknown egress | A spoke downloads from an unapproved site | allow-oracle-updates URL list, then default-deny placed last | Wider URL categories as needs appear |
| **Information disclosure:** the VTAP copy itself | Mirrored app traffic sniffed by someone with collector access | Collector NSG admits only UDP 4789; VTAP is off by default | Encrypting app traffic end to end (OCI-NET.05) |
| **Repudiation** | "The firewall never saw it" | Traffic and threat logs in oci-net-fw-logs | SIEM feed (OCI-SEC.06) |
| **Denial of service:** the firewall in the path | Firewall left on and the budget runs out, or it's removed and transit breaks | enable_network_firewall defaults off; switching back sets next_hop_ip to the router again | Budget alert (COST.md) |

Design decision: [ADR-001](adr-001-zpr-with-nsgs.md). Full picture: [solution report](solution-report.md).
