# OCI-SEC.08: threat notes

A short STRIDE pass on Zero Trust Packet Routing across hub and spoke. Nothing here has been tested against a live tenancy yet.

| Threat | Example at AgbabuLLC | Control in this lab | Left for later |
|---|---|---|---|
| **Elevation of privilege:** NSG opened by mistake | db NSG admits the DMZ on 1521 | No ZPR statement for web → db; enforce mode drops it | — |
| **Elevation of privilege:** cross-VCN movement | web in the hub reaches db in the spoke | Policies name tier and VCN attributes | — |
| **Tampering:** attributes changed | Someone relabels a host tier:app | Attributes are IAM-controlled; changes are audited | Alert on security-attribute changes |
| **Denial of service:** a missing allow | Bastion SSH breaks after enforcement | oci-sec-bastion-ssh policy for 10.1.0.0/24 → app, db on 22 | — |

Design decision: [ADR-001](adr-001-allow-only-no-deny.md). Full picture: [solution report](solution-report.md).
