# OCI-NET.08 · Private endpoints and hybrid DNS

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.08-private-endpoints-dns/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | Obattin Inc. (fictional) |
| **The problem** | Obattin's auditors want Object Storage and the database reachable only from inside the VCN, and on-prem names (corp.example.local) must resolve from OCI. |
| **What must stay true** | Bucket and database traffic stays on private IPs; the public Object Storage name is untouched; on-prem names resolve through the tunnel. |
| **Portfolio** | Network · project 8 of 10 |

---

## 1. The business scenario

The audit found app servers reaching Object Storage over its public endpoint and a database with a public address. This project gives Object Storage a private endpoint inside the app subnet, puts the database behind a private endpoint only, and adds a DNS forwarder so OCI workloads can resolve on-prem names over the VPN.

## 2. The journey, step by step

1. The app server uploads a report using the private endpoint name; it resolves to 10.0.1.x.
2. Object Storage receives it through the private endpoint. The public objectstorage name still resolves to a public address: nothing else changed.
3. The app connects to adb.internal.example.com on 1521; the database has no public endpoint at all.
4. The VCN resolver answers adb.internal.example.com from the private view.
5. A lookup for dc1.corp.example.local matches the forwarding rule and goes to on-prem DNS over the VPN.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-prod-vcn · 10.0.0.0/16"]
      subgraph g2["app 10.0.1.0/24"]
        app["App server"]
        pe["Object Storage PE<br/>ocinetpe-… private name"]
        nsgep["NSG endpoints<br/>443 + 53 from 10.0/16"]
        fwd["Resolver endpoint<br/>forwarder 10.0.1.53"]
      end
      subgraph g3["db 10.0.2.0/24"]
        adb["oci-net-adb<br/>private only · ⚠ paid, off"]
        nsgdb["NSG db"]
      end
      resolver["VCN resolver"]
      view["Private view<br/>adb.internal.example.com"]
      rule["Forwarding rule<br/>corp.example.local → on-prem"]
    end
    os["Object Storage<br/>bucket"]
    drg["DRG + VPN<br/>OCI-NET.02"]
  end
  subgraph g4["On-premises"]
    ondns["On-prem DNS<br/>192.168.1.53"]
  end
  app -- "443 private" --> pe
  pe -- "private endpoint" --> os
  nsgep --> pe
  app -- "1521 (private)" --> adb
  nsgdb --> adb
  app -- "DNS query" --> resolver
  resolver --> view
  resolver --> rule
  rule --> fwd
  fwd -- "53" --> drg
  drg -- "VPN" --> ondns
```

Colours in the interactive version: **Private data** (App → Object Storage private endpoint, and app → ADB private endpoint: no public IPs on the path.), **Hybrid DNS** (Queries for corp.example.local → forwarder 10.0.1.53 → DRG → VPN → on-prem DNS.), **Name resolution** (The VCN resolver answers internal names from the private view.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| App server | — | — | — |
| Object Storage PE | A private IP in the app subnet for Object Storage | Bucket traffic over the public endpoint | Private endpoint with prefix ocinetpe; the public objectstorage name is untouched |
| NSG endpoints | Guards the private endpoint and the forwarder | — | TCP 443 and TCP/UDP 53 from 10.0.0.0/16 |
| Resolver endpoint | Sends matching queries to on-prem DNS | — | Forwarding endpoint at 10.0.1.53 (output feeds OCI-NET.05 forwarding_rules) |
| oci-net-adb | Autonomous Database with no public access | — | Private endpoint in the db subnet, NSG db; enable_private_adb |
| NSG db | — | — | — |
| VCN resolver | — | — | — |
| Private view | Maps the ADB name to its private IP | — | Record in the OCI-NET.05 private zone |
| Forwarding rule | Which names go on-prem | — | OCI-NET.05 forwarding_rules = this project's output |
| Object Storage | — | — | — |
| DRG + VPN | — | — | — |
| On-prem DNS | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Object Storage PE | NSG endpoints, Object Storage private endpoint | Bucket traffic on a private IP |
| 2 · Hybrid DNS | Forwarding resolver endpoint 10.0.1.53, forwarding rules output for OCI-NET.05 | On-prem names resolve from OCI |
| 3 · Private ADB (paid, off) | ADB with private endpoint only, NSG db, adb.internal.example.com record | Database with no public address |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | dig ocinetpe-&lt;ns&gt;.private.objectstorage… | 10.0.1.x | not run yet |
| B | oci os object list --endpoint https://ocinetpe-… | Objects listed through the private endpoint | not run yet |
| C | dig objectstorage.&lt;region&gt;.oraclecloud.com | Still the public address | not run yet |
| D | dig adb.internal.example.com (if enabled) | Private ADB IP | not run yet |
| E | dig dc1.corp.example.local (needs a live VPN) | Answered by on-prem DNS | not run yet |

## 7. Design rules

- The private endpoint gets its own name; the public Object Storage name keeps working for everything else.
- One NSG guards both the private endpoint (443) and the forwarder (53).
- The private ADB is paid (2 ECPU minimum), so it's off by default.
- Forwarding rules are attached in OCI-NET.05, which owns the resolver.

---

Why it's built this way: [ADR-001](adr-001-private-endpoint-vs-sgw.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
