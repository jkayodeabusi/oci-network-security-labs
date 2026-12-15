# OCI-SEC.02 · Hub-and-spoke network security

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.02-hub-spoke-network-security/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | Obattin Inc. (fictional) |
| **The problem** | Obattin's internet-facing web tier sits in a hub DMZ behind a WAF. Its app and database tiers sit in a spoke with no internet route of their own. Admins reach servers only through OCI Bastion, from one known IP. |
| **What must stay true** | OWASP attacks get 403, floods get 429; app admits 8080 only from the DMZ, db admits 1521 only from app; SSH only through Bastion from one /32. |
| **Portfolio** | Security · project 2 of 10 |

---

## 1. The business scenario

The customer portal is moving to OCI and will be attacked from day one. The web tier faces the internet, but only through a WAF that blocks the OWASP classics and rate-limits floods. Everything behind it lives in a spoke that can't reach the internet except through the hub, and the only way to a shell is a Bastion session from the admin's own IP.

## 2. The journey, step by step

1. A customer request reaches the WAF on the load balancer.
2. An attacker sends ?id=1' OR '1'='1. The SQLi rule answers 403; 1100 requests in a minute start getting 429.
3. Clean requests pass to the LB and the web endpoint on 8080.
4. Web calls the app tier. The DMZ route sends 10.1/16 to the hub router, which forwards to the DRG.
5. The spoke app endpoint accepts 8080 because NSG app allows the DMZ.
6. App queries db on 1521. Web can't: NSG db only admits the app NSG.
7. An admin opens a managed SSH session through Bastion from their /32. From any other IP the request is rejected.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["oci-sec-hub-vcn · 10.0.0.0/16"]
    subgraph g1["dmz 10.0.0.0/24 (public)"]
      waf["oci-sec-waf-policy<br/>OWASP set · rate limit"]
      lb["oci-sec-dmz-lb<br/>10 Mbps · HTTP :80"]
      web["oci-sec-web-endpoint<br/>10.0.0.10:8080 · NSG web"]
    end
    subgraph g2["fw 10.0.1.0/24 (private)"]
      router["oci-sec-hub-router<br/>10.0.1.10 · skip src/dst"]
    end
  end
  subgraph g3["oci-sec-spoke-vcn · 10.1.0.0/16"]
    subgraph g4["app 10.1.0.0/24"]
      app["oci-sec-app-endpoint<br/>10.1.0.10 · NSG app :8080 from DMZ"]
      bastion["ocisecbastion<br/>standard · SSH only"]
    end
    subgraph g5["db 10.1.1.0/24"]
      db["oci-sec-db-endpoint<br/>10.1.1.10 · NSG db :1521 from app NSG"]
    end
  end
  internet(("Customers"))
  attacker["Attacker<br/>SQLi, XSS, LFI, flood"]
  admin["Admin laptop<br/>bastion_client_cidr /32"]
  drg["oci-sec-drg<br/>hub ingress rt → router"]
  spokert["spoke rt<br/>0/0 → DRG"]
  nat["Hub NAT + SGW<br/>spoke egress via router"]
  internet -- "HTTP" --> waf
  attacker -. "403 / 429" .-> waf
  waf --> lb
  lb -- "8080" --> web
  web -- "10.1/16 → router" --> router
  router -- "→ DRG" --> drg
  drg -- "8080" --> app
  app -- "1521 (app NSG)" --> db
  web -. "✗ no rule: web → db" .-> db
  admin -- "SSH from /32" --> bastion
  bastion -- "managed SSH" --> app
  bastion --> db
  router -- "0/0 → NAT" --> nat
  spokert -- "0/0" --> drg
```

Colours in the interactive version: **Allowed** (Internet → WAF → LB → web → router → DRG → app 8080 → db 1521.), **Blocked** (OWASP attacks (403) and floods (429) stop at the WAF; web has no route to db's NSG.), **Admin access** (Laptop /32 → Bastion managed SSH → app or db, nothing else.), **Routing** (The spoke's only route is 0/0 → DRG, so even its egress crosses the hub router.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| Customers | — | — | — |
| Attacker | — | — | — |
| Admin laptop | — | — | — |
| oci-sec-waf-policy | Inspects every request before the load balancer | LFI, RCE, PHP, XSS, SQLi (403); more than 1000 requests in 60 s per IP (429 for 300 s) | Protection capabilities from Oracle's OWASP set; request rate limiting on the LB's WAF |
| oci-sec-dmz-lb | Public entry point | — | Always Free 10 Mbps flexible LB, backend 10.0.0.10:8080 |
| oci-sec-web-endpoint | — | — | — |
| oci-sec-hub-router | Inspection point between hub and spoke | — | DMZ rt: 10.1/16 → router; fw rt: 10.1/16 → DRG |
| oci-sec-drg | Connects hub and spoke | — | Hub ingress route table sends 0/0 and 10.0.0.0/24 to the router |
| oci-sec-app-endpoint | App tier | Anything but 8080 from the DMZ, and SSH except from Bastion | — |
| oci-sec-db-endpoint | Database tier | Anything but 1521 from the app NSG | NSG rule source is the app NSG, not a CIDR |
| ocisecbastion | The only way to a shell | SSH from any other IP; SSH to anything but the app and db NSGs | client_cidr_block_allow_list = [your IP/32]; NSG rule ssh_from_bastion |
| spoke rt | The spoke's only route | A spoke-local path to the internet | — |
| Hub NAT + SGW | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Hub, DMZ, WAF | Hub VCN, DMZ and fw subnets, LB, WAF policy and firewall, web endpoint | Public entry protected by WAF |
| 2 · Spoke and transit | Spoke VCN, DRG and route tables, router, NSGs web/app/db, endpoints | Tiers that only talk as designed |
| 3 · Bastion | Standard Bastion, client CIDR allow-list, ssh_from_bastion NSG rules | Shell access with no public IPs |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | curl http://&lt;lb&gt;/health | 200 | not run yet |
| B | curl "http://&lt;lb&gt;/?id=1' OR '1'='1" | 403 {"blocked": "oci-sec-waf"} | not run yet |
| C | 1100 requests to /health | A run of 429s after ~1000 | not run yet |
| D | Bastion managed SSH to oci-sec-app-endpoint | Shell on 10.1.0.10; rejected from another IP | not run yet |
| E | Path Analyzer 10.0.0.10 → 10.1.0.10 tcp 8080 | Reachable via oci-sec-hub-router | not run yet |

## 7. Design rules

- The WAF sits on the load balancer, so every public request is inspected before it reaches a server.
- NSG db names the app NSG as its source, so it follows the app tier wherever it moves.
- The spoke has no gateways of its own; its only route is 0/0 → DRG.
- No instance has a public IP; Bastion is the only shell path.
- WAF pricing wasn't confirmed; check Oracle's price list.

---

Why it's built this way: [ADR-001](adr-001-bastion-only-admin.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
