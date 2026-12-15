# OCI-SEC.08 · Zero Trust Packet Routing across hub and spoke

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.08-zero-trust-packet-routing/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | Obattin Inc. (fictional) |
| **The problem** | NSGs and security lists follow IP addresses. Obattin wants rules that follow the workload: web → app 8080, app → db 1521–1522, nothing else, even across VCNs and even if someone opens an NSG by mistake. |
| **What must stay true** | Four ZPR policies; endpoints labelled in enforce mode; web → db stays not reachable after break_open_db_nsg. |
| **Portfolio** | Security · project 8 of 10 |

---

## 1. The business scenario

OCI-SEC.02 built the tiers with NSGs. This project adds a second layer that names workloads instead of addresses, works across the hub and spoke VCNs, and has no web → db statement at all. With ZPR enforcing, anything not allowed is dropped, so a mistaken NSG change can't open the database.

## 2. The journey, step by step

1. The DMZ load balancer sends to the web endpoint; oci-sec-web-tier allows 10.0.0.0/24 → tier:web 8080.
2. Web calls app across VCNs. oci-sec-web-to-app names tier:web in vcn:hub and tier:app in vcn:spoke.
3. App queries db on 1521; oci-sec-app-to-db allows it.
4. There's no web → db statement. With ZPR enforcing, anything not allowed is dropped.
5. The drill opens the db NSG to the DMZ. Web → db 1521 still times out.
6. Path Analyzer's web-to-db-1521 test now names ZPR as the blocker.

## 3. Architecture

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

Colours in the interactive version: **Allowed** (LB → web 8080 → (cross-VCN) app 8080 → db 1521–1522.), **Denied** (There's no web → db statement, so it stays blocked even after the NSG drill.), **Admin SSH** (Bastion subnet → app and db on 22 only.), **Policy** (Attributes in oci-sec-tiers and the four ZPR policies.), **Proof** (Path Analyzer verdicts.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| oci-sec-dmz-lb | — | — | — |
| web endpoint | Labelled oci-sec-tiers.tier = web | — | OCI-SEC.02 zpr_attributes = true |
| DRG + router | — | — | — |
| app endpoint | — | — | — |
| db endpoint | — | — | — |
| Bastion subnet | — | — | — |
| oci-sec-tiers | Security attribute namespace (root) | — | Attributes on the VCNs and endpoints, enforce mode |
| 4 ZPR policies | The only allowed flows | Everything else, including web → db | e.g. in oci-sec-tiers.vcn:spoke VCN allow oci-sec-tiers.tier:app endpoints to connect to oci-sec-tiers.tier:db endpoints with protocol='tcp/1521-1522' |
| break_open_db_nsg | The drill | — | Set it back to false after the test |
| Path Analyzer | Names ZPR as the blocker | — | web-to-app-8080, app-to-db-1521, web-to-db-1521, web-to-app-22 |
| ZPR configuration | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Label workloads | Re-apply OCI-SEC.02 with zpr_attributes = true | VCNs and endpoints carry attributes |
| 2 · ZPR policies | ZPR configuration, namespace, attributes, four policies | Only the designed flows exist |
| 3 · Prove it | Saved Path Analyzer tests and the break_open_db_nsg drill | ZPR named as the blocker |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| 1 | oci-sec web-to-app-8080 | Reachable | not run yet |
| 2 | oci-sec app-to-db-1521 | Reachable | not run yet |
| 3 | oci-sec web-to-db-1521 (before and after the drill) | Not reachable; after the drill ZPR is named | not run yet |
| 4 | oci-sec web-to-app-22 | Not reachable | not run yet |
| 5 | From web: curl 10.1.0.10:8080/health / nc -zv 10.1.1.10 1521 | Works / times out | not run yet |

## 7. Design rules

- ZPR policies name attributes, so they hold across the hub and spoke VCNs.
- There's deliberately no deny statement: with enforce mode, no allow means dropped.
- If OCI-NET.04 already enabled ZPR, set enable_zpr_configuration = false.

---

Why it's built this way: [ADR-001](adr-001-allow-only-no-deny.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
