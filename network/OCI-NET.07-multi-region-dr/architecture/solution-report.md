# OCI-NET.07 · Multi-region disaster recovery network

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.07-multi-region-dr/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | If London fails, AgbabuLLC runs from Frankfurt. The two regions need a private link, and traffic between them must still cross the primary hub's inspection point. |
| **What must stay true** | Spokes reach the DR hub only through the primary hub next hop; nothing bypasses inspection; no public internet between regions. |
| **Portfolio** | Network · project 7 of 10 |

---

## 1. The business scenario

AgbabuLLC's regulator expects a tested recovery plan. This project builds a DR hub in eu-frankfurt-1 and peers the two DRGs over Oracle's backbone with a Remote Peering Connection. Replication and failover tests go across it, and the primary DRG's route tables make sure traffic from the spokes still goes through the hub first. It needs a paid account, because Free Tier tenancies are limited to the home region (review N18).

## 2. The journey, step by step

1. A replication job in spoke-a sends to 10.200.0.10. Its only route is 0/0 → DRG.
2. The from-spokes table sends it to the hub, where the next hop inspects it like any other flow.
3. Leaving the hub, the from-hub table now has 10.200/16 → RPC.
4. The RPC pair carries it across Oracle's backbone; it never touches the internet.
5. The DR DRG delivers to the DR hub subnet. Replies come back through from-rpc, which sends them to the hub first.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["uk-london-1 (primary)"]
    sa["spoke-a<br/>10.20.0.0/16"]
    pa["Path Analyzer<br/>spoke-a → DR hub"]
    sb["spoke-b<br/>10.21.0.0/16"]
    fromhub["DRG rt from-hub<br/>+ 10.200/16 → RPC"]
    drg["oci-net-shared-drg"]
    hub["Hub next hop<br/>router or firewall"]
    rpcp["oci-net-rpc-primary"]
    fromrpc["DRG rt from-rpc<br/>spokes → hub-attach"]
  end
  subgraph g1["eu-frankfurt-1 (DR)"]
    subgraph g2["oci-net-dr-hub · 10.200.0.0/16"]
      drfw["DR fw subnet<br/>10.200.0.0/24"]
      drnat["DR NAT"]
      drsgw["DR service gw"]
    end
    rpcd["oci-net-rpc-dr"]
    drdrg["oci-net-dr-drg"]
    drrt["dr-drg-rt<br/>10/8 → RPC"]
  end
  sa -- "10.200/16 → hub" --> drg
  drg -- "inspect first" --> hub
  hub -- "→ RPC" --> rpcp
  drg --> fromhub
  rpcp -- "Oracle backbone" --> rpcd
  rpcd --> drdrg
  drdrg -- "10.200.0.0/24" --> drfw
  drdrg --> drrt
  rpcp -- "return via hub" --> fromrpc
  drfw --> drnat
  sa -. "✗ no bypass of the hub" .-> rpcp
  pa -. "hops include the hub" .-> hub
```

Colours in the interactive version: **Cross-region** (spoke → primary DRG → hub next hop → DRG → RPC → backbone → DR DRG → DR hub.), **Route tables** (from-hub sends 10.200/16 to the RPC; from-rpc sends returning traffic to the hub first.), **No bypass** (Spokes never route straight to the RPC.), **Proof** (Path Analyzer: spoke-a → DR hub tcp 8080 shows the hub and the RPC in the hops.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| spoke-a | — | — | — |
| Path Analyzer | — | — | — |
| spoke-b | — | — | — |
| DRG rt from-hub | Sends DR-bound traffic leaving the hub to the RPC | — | Static 10.200.0.0/16 → rpc-to-dr attachment |
| oci-net-shared-drg | Primary DRG | — | Spokes still use from-spokes: 0/0 → hub |
| Hub next hop | Inspects every flow, including DR traffic | — | OCI-NET.03 extra_hub_to_drg_cidrs = [10.200.0.0/16] |
| oci-net-rpc-primary | Primary side of the peering | — | Peered with oci-net-rpc-dr |
| DRG rt from-rpc | Traffic arriving from DR goes to the hub first | DR reaching spokes around the inspection point | 10.20/16, 10.21/16 → hub attachment (oci_core_drg_attachment_management) |
| oci-net-rpc-dr | DR side of the peering | — | — |
| oci-net-dr-drg | DR region DRG | — | — |
| dr-drg-rt | — | — | — |
| DR fw subnet | Where DR workloads land | — | Route table: 10.0.0.0/8 → DR DRG, 0/0 → NAT, OSN → SGW |
| DR NAT | — | — | — |
| DR service gw | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · DR hub | DR hub VCN 10.200/16, NAT, SGW, route table, subnet (DR region provider) | A landing zone in Frankfurt |
| 2 · Peering | DR DRG, RPC pair, peering, DR DRG table | Private backbone link, Peered |
| 3 · Primary routing | from-hub rule, from-rpc table, OCI-NET.03 extra_hub_to_drg_cidrs | Cross-region traffic inspected in the primary hub |
| 4 · Prove it | Path Analyzer test spoke-a → DR hub | Hop list with hub and RPC |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | RPC attachments in both regions | Peered | not run yet |
| B | oci-net-drg-rt-from-hub → Get all route rules | 10.200.0.0/16 → rpc-to-dr | not run yet |
| C | Path Analyzer spoke-a → DR hub tcp 8080 | spoke-a → DRG → hub next hop → DRG → RPC → DR DRG → DR VCN | not run yet |

## 7. Design rules

- Returning traffic from DR goes to the hub attachment first (from-rpc table), so both directions are inspected.
- The DR hub range 10.200/16 doesn't overlap anything in the address plan.
- Free Tier tenancies can't subscribe to a second region (review N18).
- For www failover, point OCI-NET.05 secondary_answer_ip at a DR load balancer.

---

Why it's built this way: [ADR-001](adr-001-rpc-through-hub.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
