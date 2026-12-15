# OCI-NET.04 · Network Firewall, Zero Trust Packet Routing and VTAP

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.04-firewall-zpr-vtap/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | AgbabuLLC wants three layers on the same traffic: a firewall that inspects east-west flows, identity-based rules that hold even if an NSG is opened by mistake, and a copy of app traffic for forensics. |
| **What must stay true** | web → app → db only, enforced by ZPR as well as NSGs; spoke-to-spoke traffic inspected with IDS; default deny last. |
| **Portfolio** | Network · project 4 of 10 |

---

## 1. The business scenario

AgbabuLLC's auditors found that one mistyped NSG rule could expose the database. They asked for a second, independent control that follows the workload rather than its IP, a firewall with intrusion detection between spokes, and a way to capture app traffic during an incident. The firewall is paid ($2.75/hour), so it sits behind a switch that defaults off.

## 2. The journey, step by step

1. spoke-a calls spoke-b on 8080. The DRG's next hop is now the firewall; rule 1 inspects it with IDS.
2. Clean traffic continues to spoke-b. A path-traversal string in the URL lands in the threat log.
3. Inside prod, web calls app on 8080. Both the NSG and a ZPR policy allow it.
4. app queries db on 1521. Allowed by NSG and ZPR.
5. Someone opens the db NSG to web (break_open_db_nsg). The packet still drops: ZPR has no allow and an explicit deny.
6. During an incident, the VTAP mirrors app traffic to the collector for packet capture.

## 3. Architecture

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

Colours in the interactive version: **Allowed** (Spoke-to-spoke through the firewall; web → app → db inside prod.), **Denied** (web → db is denied by ZPR, so opening the NSG by mistake changes nothing.), **VTAP mirror** (A copy of the app VNIC's traffic goes to a collector over VXLAN UDP 4789.), **Policy** (Firewall policy, ZPR policies and the attributes they match on.), **Evidence** (Firewall threat logs and Path Analyzer verdicts.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| oci-net-network-firewall | Inspects spoke-to-spoke traffic | Known attacks (IDS), anything not in the policy | Rules: inspect-spoke-to-spoke-apps (INSPECT + IDS), allow-oracle-updates, default-deny LAST |
| oci-net-fw-policy | Address list spokes, services app-8080 / db-oracle, URL list for updates | — | default-deny positioned after every other rule |
| oci-net-fw-logs | Evidence for every allowed and blocked flow | — | trafficlog and threatlog |
| oci-net-shared-drg | Sends spoke traffic to the next hop | — | OCI-NET.03 next_hop_ip = 10.100.0.20 |
| spoke-a | — | — | — |
| spoke-b | — | — | — |
| oci-net-zpr-web | Web tier endpoint | — | Security attribute oci-net-tiers.tier = web (enforce) |
| oci-net-zpr-app | App tier endpoint | — | tier = app |
| oci-net-zpr-db | Database tier endpoint | web → db even with the NSG opened | tier = db |
| oci-net-app-vtap | Mirrors the app VNIC's packets | — | Capture filter; target = collector; enable_vtap |
| VTAP collector | Receives mirrored traffic (VXLAN) | — | Collector NSG admits UDP 4789 only |
| Path Analyzer | Names ZPR as the blocker | — | web-to-db-1521 stays not reachable after the break-it |
| ZPR policies | Allow web→app 8080, app→db 1521-1522, NLB subnet→db; explicit deny web→db | Any flow without an allow, whatever the NSGs say | in oci-net-tiers.vcn:prod VCN allow … (Oracle's ZPR grammar, review X4) |
| Security attributes | Labels on the VCN and the endpoints (never subnets, review X5) | — | ENUM values web/app/db/admin; vcn = prod |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Tier endpoints | Three A1 instances with tier attributes and NSGs | Real sources and destinations for every test |
| 2 · ZPR | ZPR configuration, namespace oci-net-tiers, attributes, four policies | Identity-based rules on top of NSGs |
| 3 · Network Firewall (paid, off) | Firewall policy, firewall at 10.100.0.20, logs; then OCI-NET.03 next_hop_ip | East-west inspection with IDS |
| 4 · VTAP (off) | Capture filter, collector and VTAP | Forensic copy of app traffic |
| 5 · Prove it | Path Analyzer tests and the break_open_db_nsg drill | ZPR shown as an independent control |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | Path Analyzer zpr web-to-app-8080 | Reachable | not run yet |
| B | Path Analyzer zpr app-to-db-1521 | Reachable | not run yet |
| C | Path Analyzer zpr web-to-db-1521 (also after break-it) | Not reachable; ZPR named as the blocker | not run yet |
| D | OCI-NET.03 spoke-a → spoke-b analysis | Hops show oci-net-network-firewall | not run yet |
| E | curl with ../../etc/passwd from spoke-a | Entry in oci-net-fw-threatlog | not run yet |

## 7. Design rules

- ZPR statements use Oracle's grammar: in &lt;vcn attribute&gt; VCN allow &lt;src&gt; endpoints to connect to &lt;dst&gt; endpoints with protocol='tcp/8080' (review X4).
- Attributes go on the VCN and the endpoints, never on subnets (review X5).
- The NLB health checks come from the db subnet, so ZPR has an allow for 10.0.2.0/24 → tier:db.
- The firewall's default-deny rule is positioned last explicitly.
- The firewall costs about $66/day; enable it only for the session you test it in.

---

Why it's built this way: [ADR-001](adr-001-zpr-with-nsgs.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
