# OCI-NET.01 · VCN foundation and segmentation: architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-prod-vcn · 10.0.0.0/16"]
      subgraph g2["web 10.0.0.0/24 · public"]
        nsgweb["NSG web<br/>:443 / :80 from internet"]
        rtpub["public-rt<br/>0/0 → IGW"]
      end
      subgraph g3["app 10.0.1.0/24 · private"]
        nsgapp["NSG app<br/>:8080 from NSG web"]
        rtpriv["private-rt<br/>0/0 → NAT · OSN → SGW"]
      end
      subgraph g4["db 10.0.2.0/24 · private"]
        nsgdb["NSG db<br/>:1521-1522 from NSG app"]
        sl["Security lists<br/>ICMP only"]
        rtiso["isolated-rt<br/>OSN → SGW only"]
      end
      igw["Internet gateway"]
      nat["NAT gateway"]
      sgw["Service gateway"]
    end
    subgraph g5["oci-net-nonprod-vcn · 10.1.0.0/16"]
      napp["non-prod app<br/>10.1.1.0/24"]
      ndb["non-prod db<br/>10.1.2.0/24"]
      nsl["nonprod-sl<br/>no NSGs in non-prod"]
    end
    osn["Oracle Services<br/>Network"]
    drg["oci-net-shared-drg"]
    drgrt["drg-rt-isolated-vcns<br/>imports IPSec + FastConnect only"]
  end
  subgraph g6["On-premises"]
    onprem["On-premises<br/>192.168.0.0/16"]
  end
  internet(("Internet<br/>customers"))
  internet -- "443" --> igw
  igw --> nsgweb
  nsgweb -- "8080" --> nsgapp
  nsgapp -- "1521" --> nsgdb
  nsgapp -- "patches" --> nat
  nat -. "outbound only" .-> internet
  nsgdb -- "backups" --> sgw
  sgw --> osn
  nsgweb -. "✗ web → db 1521" .-> nsgdb
  rtpriv -- "192.168/16 → DRG" --> drg
  drg --> drgrt
  drgrt -- "IPSec / FastConnect" --> onprem
  drg -- "nonprod attach" --> napp
  napp -. "✗ no prod route imported" .-> nsgapp
```

## Trust boundaries

1. **Internet → web subnet:** the only IGW route is on public-rt; NSG web admits 443/80.
2. **web → app → db:** each NSG admits only the previous tier's NSG, on one port range.
3. **db → anywhere:** isolated-rt has one rule, Oracle services through the service gateway.
4. **prod ↔ non-prod:** both attachments use oci-net-drg-rt-isolated-vcns, which imports only IPSec and FastConnect routes.

## Optional and paid parts (switches default off)

- `route_onprem_via_drg` (set after OCI-NET.02): private-rt sends 192.168.0.0/16 to the DRG and NSG app admits 8080 from on-prem.
- `zpr_vcn_value = "prod"` (set after OCI-NET.04): labels the prod VCN for Zero Trust Packet Routing.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.01-vcn-foundation/architecture/solution-report.html).
