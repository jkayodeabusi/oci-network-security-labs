# OCI-NET.03 · Hub-and-spoke with transit routing

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.03-hub-spoke-transit/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | Each AgbabuLLC app team gets a spoke VCN. Spokes may not talk directly or reach the internet on their own: every flow crosses one inspection point in a hub. |
| **What must stay true** | spoke ↔ spoke and spoke → internet both cross the hub next hop, in both directions; there is no path around it. |
| **Portfolio** | Network · project 3 of 10 |

---

## 1. The business scenario

AgbabuLLC's app teams want their own networks, and security wants one place to inspect every flow between them and to the internet. The source design pointed the hub's DRG attachment at a NAT gateway, which OCI doesn't allow (review X2). This build puts a forwarding VM's private IP in the hub as the next hop; OCI-NET.04 later swaps it for a Network Firewall by changing one variable.

## 2. The journey, step by step

1. spoke-a calls 10.21.0.10:8080. Its only route is 0/0 → DRG, and the from-spokes table sends everything to the hub.
2. The hub attachment's ingress route table hands the packet to the router's private IP 10.100.0.10.
3. The router forwards it back to the DRG; the from-hub table delivers it to spoke-b. The reply makes the same trip.
4. spoke-a downloads a package: DRG → router → NAT → internet. Spoke instances have no public IPs, so NAT, not an IGW (review X3).
5. The reply returns through NAT, whose own route table sends spoke CIDRs back to the router.
6. Stop the router and run the tests again: both are unreachable. There is no path around the hub.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-spoke-a · 10.20.0.0/16"]
      a["spoke-a-test<br/>10.20.0.10 · 0/0 → DRG"]
    end
    subgraph g2["oci-net-spoke-b · 10.21.0.0/16"]
      b["spoke-b-test<br/>10.21.0.10:8080"]
    end
    subgraph g3["oci-net-hub · 10.100.0.0/16"]
      subgraph g4["fw subnet 10.100.0.0/24"]
        router["oci-net-hub-router<br/>10.100.0.10 · skip src/dst"]
        fwrt["fw-rt<br/>0/0 → NAT · spokes → DRG"]
      end
      ingress["hub ingress rt<br/>0/0 → 10.100.0.10"]
      nat["oci-net-hub-nat"]
      sgw["Service gateway"]
      natrt["NAT return rt<br/>spokes → 10.100.0.10"]
    end
    pa["Path Analyzer<br/>2 saved tests"]
    drg["oci-net-shared-drg"]
    rts["DRG rt from-spokes<br/>0/0 → hub-attach"]
    rth["DRG rt from-hub<br/>10.20/16, 10.21/16 → spokes"]
  end
  internet(("Internet"))
  a -- "0/0" --> drg
  drg --> rts
  drg -- "hub-attach" --> ingress
  ingress -- "→ 10.100.0.10" --> router
  router -- "spokes → DRG" --> drg
  drg --> rth
  drg -- "from-hub table" --> b
  router --> fwrt
  router -- "0/0" --> nat
  nat --> internet
  nat -. "replies" .-> natrt
  router -- "OSN" --> sgw
  a -. "✗ no direct route" .-> b
  pa -. "saved tests" .-> drg
```

Colours in the interactive version: **East-west** (spoke-a → DRG → hub ingress rt → router 10.100.0.10 → DRG → spoke-b. The reply takes the same path back.), **Internet egress** (spoke → DRG → router → NAT → internet; replies come back NAT → router → DRG → spoke.), **Blocked** (Spokes have no route to each other except through the hub, and no internet route of their own.), **Route tables** (Four route tables make every direction hit the same private IP.), **Proof** (Path Analyzer shows the router in the hops; stopping the router makes both tests unreachable.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| spoke-a-test | Test client in spoke-a | — | Spoke route table has one rule: 0.0.0.0/0 → DRG |
| spoke-b-test | Test server in spoke-b | — | python http server on 8080 (app-cloud-init.sh) |
| Path Analyzer | Proves the hops without sending traffic | — | spoke-a→spoke-b 8080 and spoke-a→internet 443 |
| oci-net-shared-drg | Every spoke and the hub attach here | — | Spoke attachments use from-spokes; hub attachment uses from-hub |
| DRG rt from-spokes | Sends everything a spoke emits to the hub | spoke → spoke direct | Static 0.0.0.0/0 → hub attachment |
| DRG rt from-hub | Delivers traffic leaving the hub to the right spoke | — | One static rule per spoke CIDR |
| oci-net-hub-router | The inspection point: owns the private IP that every route points to | Traffic that tries to skip the hub | skip_source_dest_check = true; ip_forward on (Always Free A1) |
| fw-rt | Routes out of the inspection subnet | — | 0/0 → NAT, OSN → SGW, 10.20/16 and 10.21/16 → DRG |
| hub ingress rt | VCN route table on the hub's DRG attachment (review X2) | Traffic entering the hub and going nowhere | 0.0.0.0/0 → private IP 10.100.0.10 (OCI-NET.04: 10.100.0.20) |
| oci-net-hub-nat | Shared internet egress for every spoke | — | Its own route table sends spoke CIDRs back to the router |
| Service gateway | Oracle services without the internet | — | fw-rt: OSN → SGW |
| NAT return rt | Makes replies from the internet cross the router too | — | 10.20/16, 10.21/16 → 10.100.0.10 |
| Internet | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Hub VCN and gateways | Hub VCN, fw subnet, NAT and service gateways | A hub that can reach the internet and Oracle services |
| 2 · Spokes and DRG tables | spoke-a, spoke-b, their attachments, from-spokes and from-hub DRG tables | Spokes routed only to the hub |
| 3 · Next hop | Router VM, hub ingress route table, fw-rt, NAT return table | Every flow crosses 10.100.0.10 both ways |
| 4 · Prove it | Optional test instances and two saved Path Analyzer tests | Verdicts that name the router |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | Path Analyzer spoke-a → spoke-b tcp 8080 | Reachable; hops DRG → hub-attach → oci-net-hub-router → DRG → spoke-b | not run yet |
| B | Path Analyzer spoke-a → internet tcp 443 | Reachable via NAT gateway oci-net-hub-nat | not run yet |
| C | From spoke-a-test: traceroute -T -p 8080 10.21.0.10 | First hop 10.100.0.10 | not run yet |
| D | Break it: stop the router | Both analyses unreachable | not run yet |

## 7. Design rules

- A route table on a DRG attachment can target only a private IP, a service gateway or an LPG, so the hub needs a forwarding private IP (review X2).
- The NAT gateway's own route table sends replies back to the router, so both directions cross the same point.
- Spokes use 10.20/16 and 10.21/16, not the prod and non-prod ranges they overlapped with in the source (review X1).
- Spoke internet goes out through NAT: spoke instances have no public IPs (review X3).
- Swapping in the Network Firewall is one variable: next_hop_ip = 10.100.0.20.

---

Why it's built this way: [ADR-001](adr-001-private-ip-next-hop.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
