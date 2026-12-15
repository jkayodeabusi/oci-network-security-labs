# OCI-SEC.08 · Zero Trust Packet Routing across hub and spoke: architecture

```mermaid
flowchart LR
  subgraph g0["oci-sec-hub-vcn · vcn:hub"]
    lb["oci-sec-dmz-lb<br/>10.0.0.0/24"]
    web["web endpoint<br/>tier:web · enforce"]
  end
  subgraph g1["oci-sec-spoke-vcn · vcn:spoke"]
    app["app endpoint<br/>tier:app · 10.1.0.10"]
    db["db endpoint<br/>tier:db · 10.1.1.10"]
    bastion["Bastion subnet<br/>10.1.0.0/24 → tcp/22"]
  end
  drg["DRG + router<br/>OCI-SEC.02"]
  ns["oci-sec-tiers<br/>tier: web|app|db · vcn: hub|spoke"]
  pol["4 ZPR policies<br/>web-tier · web-to-app · app-to-db · bastion-ssh"]
  break["break_open_db_nsg<br/>db NSG admits DMZ on 1521"]
  pa["Path Analyzer<br/>4 saved tests"]
  cfg["ZPR configuration<br/>skip if OCI-NET.04 did it"]
  lb -- "8080 (web-tier)" --> web
  web -- "cross-VCN" --> drg
  drg -- "web-to-app 8080" --> app
  app -- "app-to-db 1521" --> db
  web -. "✗ no statement" .-> db
  bastion -- "22" --> app
  bastion -- "22" --> db
  ns --> pol
  cfg --> pol
  pol -. "enforced per packet" .-> db
  break -. "opens NSG only" .-> db
  pa -. "verdict: ZPR" .-> db
```

## Trust boundaries

1. **Every flow:** must match an NSG rule and a ZPR policy.

## Optional and paid parts (switches default off)

- `enable_zpr_configuration`, `break_open_db_nsg`.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.08-zero-trust-packet-routing/architecture/solution-report.html).
