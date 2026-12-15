# OCI-NET.04 · Network Firewall, Zero Trust Packet Routing and VTAP: architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-hub · fw subnet 10.100.0.0/24"]
      fw["oci-net-network-firewall<br/>10.100.0.20 · ⚠ paid, off"]
      fwpol["oci-net-fw-policy<br/>3 rules · deny last"]
      fwlog["oci-net-fw-logs<br/>traffic + threat logs"]
    end
    subgraph g2["oci-net-prod-vcn · oci-net-tiers.vcn:prod"]
      web["oci-net-zpr-web<br/>tier:web · 10.0.0.10"]
      app["oci-net-zpr-app<br/>tier:app · 10.0.1.10"]
      db["oci-net-zpr-db<br/>tier:db · 10.0.2.10"]
      vtap["oci-net-app-vtap<br/>⚠ off by default"]
      coll["VTAP collector<br/>10.0.1.20 · UDP 4789"]
    end
    drg["oci-net-shared-drg"]
    sa["spoke-a<br/>10.20.0.0/16"]
    sb["spoke-b<br/>10.21.0.0/16"]
    pa["Path Analyzer<br/>zpr tests"]
    zpr["ZPR policies<br/>namespace oci-net-tiers"]
    attr["Security attributes<br/>tier, vcn"]
  end
  sa -- "8080" --> drg
  drg -- "next hop 10.100.0.20" --> fw
  drg -- "after inspection" --> sb
  fw --> fwpol
  fw -- "IDS alerts" --> fwlog
  web -- "8080 ✓" --> app
  app -- "1521 ✓" --> db
  web -. "✗ ZPR deny (even if the NSG opens)" .-> db
  app -- "mirror" --> vtap
  vtap -- "VXLAN 4789" --> coll
  zpr -. "evaluated per packet" .-> db
  attr --> zpr
  pa -. "verdict names ZPR" .-> db
```

## Trust boundaries

1. **Spoke ↔ spoke:** the firewall policy; anything not inspected or allowed hits default-deny.
2. **Inside prod:** NSGs and ZPR must both allow a flow. ZPR has an explicit deny for web → db.

## Optional and paid parts (switches default off)

- `enable_network_firewall` (⚠ $2.75/hour).
- `enable_vtap`: collector VM + VTAP.
- `break_open_db_nsg`: the drill.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.04-firewall-zpr-vtap/architecture/solution-report.html).
