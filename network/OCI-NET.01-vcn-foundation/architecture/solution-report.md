# OCI-NET.01 · VCN foundation and segmentation

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.01-vcn-foundation/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | Obattin Inc. (fictional) |
| **The problem** | Obattin needs a production network and a non-production network that can't reach each other, and three production tiers where each tier talks only to the next. |
| **What must stay true** | Internet reaches the web tier only; app reaches db only; the db tier has no internet route; prod and non-prod never route to each other. |
| **Portfolio** | Network · project 1 of 10 |

---

## 1. The business scenario

Obattin Inc. is moving its customer portal to OCI. Security asked for two things before any workload lands: production and non-production must be separate networks with no path between them, and inside production the web, app and database tiers must be chained so a compromised web server can't talk to the database. Both VCNs attach to one shared DRG, which every later project builds on, so the DRG itself must not become the bridge.

## 2. The journey, step by step

1. A customer opens the portal. The only route in is public-rt → internet gateway, and NSG web admits 443.
2. The web server calls the app on 8080. NSG app accepts it because the source is in NSG web, not because of an IP range.
3. The app queries the database on 1521. NSG db accepts only members of NSG app.
4. The app server downloads a patch through the NAT gateway. Nothing on the internet can start a connection back.
5. The database writes a backup to Object Storage through the service gateway; it has no internet route at all.
6. An attacker who owns a web server tries the database directly. No NSG rule allows web → db, so the packet is dropped.
7. A non-prod server tries to reach prod. The DRG table imports only IPSec and FastConnect routes, so there is no route.

## 3. Architecture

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

Colours in the interactive version: **Customer path** (Internet → IGW → web → app 8080 → db 1521. Each hop is allowed by one NSG rule that names the previous tier.), **Outbound** (App reaches the internet through NAT (outbound only); the db tier reaches Oracle services only, through the service gateway.), **Blocked** (Web can't reach db directly, and non-prod can't reach prod: the DRG table never imports VCN routes.), **Hybrid** (On-prem routes arrive from IPSec or FastConnect (OCI-NET.02) and are the only routes the DRG table imports.), **Routing and lists** (Route tables and ICMP-only security lists: the plumbing that makes the NSG chain mean something.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| Internet | Where customers come from | — | — |
| Internet gateway | The only way in from the internet, and only the web subnet's route table points at it | Inbound traffic to app and db: their route tables have no IGW route | public-rt 0.0.0.0/0 → IGW, on the web subnet only |
| NAT gateway | Outbound-only internet for the app tier (patches, APIs) | Any connection started from the internet | private-rt 0.0.0.0/0 → NAT |
| Service gateway | Private path to Oracle services (Object Storage backups, OS updates) without the internet | Backups crossing the internet | Route rule: All <region> Services in Oracle Services Network → SGW |
| Oracle Services Network | Object Storage and other Oracle services | — | — |
| NSG web | Holds every port opening for the web tier | Anything but 443/80 to the web servers | Ingress 443 and 80 from 0.0.0.0/0 |
| NSG app | App tier accepts only from the web tier | Direct access to the app from anywhere else | Ingress 8080, source = NSG oci-net-prod-nsg-web |
| NSG db | Database accepts only from the app tier | web → db, and everything else | Ingress 1521-1522, source = NSG oci-net-prod-nsg-app |
| Security lists | Subnet-level rules, kept to ICMP so they can't undo the NSG chain | Path-MTU breakage (ICMP 3/4 allowed) | No port rules: lists and NSGs are a union, so 'all from 10/8' here would cancel every NSG (review X9) |
| public-rt | Web subnet routing | — | 0.0.0.0/0 → internet gateway |
| private-rt | App subnet routing | Inbound internet | 0.0.0.0/0 → NAT; Oracle services → SGW; 192.168/16 → DRG when route_onprem_via_drg |
| isolated-rt | Database subnet routing | Any internet path from the database | One rule: Oracle services → SGW |
| oci-net-shared-drg | The one router both VCNs (and later the VPN, hub and DR) attach to | — | Both VCN attachments use DRG route table oci-net-drg-rt-isolated-vcns |
| drg-rt-isolated-vcns | Lets each VCN learn on-prem routes and nothing else | prod ↔ non-prod routing through the DRG (review X8) | Import route distribution: match IPSEC_TUNNEL, VIRTUAL_CIRCUIT |
| On-premises | Obattin's data centre, connected in OCI-NET.02 | — | — |
| non-prod app | Developers' app subnet | — | Private subnet, route 0/0 → NAT |
| non-prod db | Developers' database subnet | — | Private subnet |
| nonprod-sl | Subnet rules for non-prod (no NSG chain here) | Traffic from outside 10/8 | All from 10.0.0.0/8, ICMP 3/4 |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · VCNs and gateways | 2 VCNs, 5 subnets, IGW, NAT and service gateways | Networks exist; nothing can talk yet |
| 2 · Routes and lists | public-rt, private-rt, isolated-rt; explicit ICMP-only security lists | Each tier has exactly the exits it needs |
| 3 · NSG chain | NSGs web, app, db, each sourced from the previous NSG | web → app → db is the only allowed order |
| 4 · DRG | oci-net-shared-drg, both attachments, the isolated-vcns DRG table and its import distribution | On-prem-ready DRG that can't bridge prod and non-prod |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | NSG db security rules | Only TCP 1521-1522 from oci-net-prod-nsg-app | not run yet |
| B | Route table oci-net-prod-isolated-rt | One rule: Oracle services → service gateway | not run yet |
| C | Security list oci-net-prod-web-sl | No port 22 from 0.0.0.0/0; ICMP only | not run yet |
| D | DRG attachments | prod and non-prod ATTACHED, both using oci-net-drg-rt-isolated-vcns | not run yet |
| E | Path Analyzer 10.0.1.10 → 10.1.1.10 TCP 22 | Not reachable: no DRG route | not run yet |

## 7. Design rules

- Every port opening lives in an NSG; security lists carry ICMP only, because lists and NSGs are evaluated as a union (review X9).
- NSG rules name the previous tier's NSG, not a CIDR, so a new server in the wrong tier gets nothing.
- The database subnet has no NAT and no IGW route: backups use the service gateway.
- Both VCN attachments use a DRG route table that imports only IPSec and FastConnect routes, so the shared DRG can't bridge prod and non-prod (review X8).
- New VCNs ship a default security list with SSH from 0.0.0.0/0; no subnet here uses it (review X6).

---

Why it's built this way: [ADR-001](adr-001-nsgs-for-tiers.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
