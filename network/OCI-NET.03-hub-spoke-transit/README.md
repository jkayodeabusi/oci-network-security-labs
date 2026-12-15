# OCI-NET.03 · Hub-and-spoke with transit routing

AgbabuLLC's application teams each get a spoke VCN. Spokes may not talk to each other directly or reach the internet on their own. Every flow goes through one inspection point in a hub, and OCI-NET.04 swaps that point for a Network Firewall.

## What you build

```
  spoke-a 10.20.0.0/16            spoke-b 10.21.0.0/16
  0/0 → DRG (only route)          0/0 → DRG (only route)
        │ spoke-a-attach                │ spoke-b-attach
        └──────────┐        ┌───────────┘
            DRG rt "from-spokes": 0/0 → hub-attach
                   ▼        ▼
              oci-net-shared-drg
                   │ hub-attach (VCN ingress rt: 0/0 → 10.100.0.10)
   ┌───────────────┴──────────── oci-net-hub 10.100.0.0/16 ──────────────┐
   │ fw subnet 10.100.0.0/24                                              │
   │   oci-net-hub-router 10.100.0.10 (forwarding VM, skip src/dst check) │
   │   fw-rt: 0/0 → NAT · OSN → SGW · 10.20/16, 10.21/16 → DRG           │
   │ NAT gw (return rt: spokes → 10.100.0.10)                             │
   └──────────────────────────────────────────────────────────────────────┘
            DRG rt "from-hub": 10.20/16 → spoke-a · 10.21/16 → spoke-b
```

Traffic from spoke-a to spoke-b goes spoke-a → DRG → hub → router → DRG → spoke-b. The return path is the same in reverse, so both directions cross the same inspection point. Internet traffic goes spoke → DRG → router → NAT, and comes back NAT → router → DRG → spoke.

## Why a router VM

A VCN route table attached to a DRG attachment can only send traffic to a **private IP**, a service gateway or an LPG. It can't target a NAT or internet gateway (review X2). The source document's "hub route table 0/0 → DRG" can't carry transit traffic. Something in the hub has to own a private IP that forwards packets.

- This lab: a small Always Free A1 VM.
- OCI-NET.04: the Network Firewall at 10.100.0.20.

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.03-hub-spoke-transit/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: A private-IP next hop in the hub instead of a NAT gateway target](architecture/adr-001-private-ip-next-hop.md) and [threat notes](architecture/threat-notes.md)

## Needs

- OCI-NET.01 (the DRG).
- 1 OCPU / 2 GB of A1 capacity for the router. Add 2 × 1 OCPU if `enable_test_instances = true`. That stays inside the Always Free budget of 4 OCPU / 24 GB.

## Cost

$0 on Always Free A1 shapes. If A1 capacity is unavailable in your AD, set `instance_shape = "VM.Standard.E5.Flex"` (billed per OCPU-hour).

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
```

## Prove it

1. **Path Analyzer** (Network Command Center → Path Analyzer → saved analyses). Run:
   - `spoke-a to spoke-b tcp 8080`: **Reachable**. The hops show DRG → hub-attach → `oci-net-hub-router` → DRG → spoke-b.
   - `spoke-a to internet tcp 443`: **Reachable via NAT gateway** `oci-net-hub-nat`. **Fixed (X3):** it isn't the IGW, because spoke instances have no public IP.
2. With `enable_test_instances = true`, open a console connection to `oci-net-spoke-a-test` (Instance → **Console connection → Launch Cloud Shell connection**). Set a password for `opc` through cloud-init or with your SSH key, then run:

   ```bash
   curl -s http://10.21.0.10:8080/health          # answer from oci-net-spoke-b-test
   traceroute -T -p 8080 10.21.0.10                # first hop 10.100.0.10
   ```

## Break it

Stop the router instance and run the two analyses again. Both become **unreachable**, which shows there's no path around the hub. Start the router again.

## Switches

| Variable | When |
|---|---|
| `next_hop_ip = "10.100.0.20"`, `deploy_router_vm = false` | after OCI-NET.04 deploys the Network Firewall |
| `extra_hub_to_drg_cidrs = ["10.200.0.0/16"]` | after OCI-NET.07 builds the DR hub |

## Clean up

`terraform destroy` here, after OCI-NET.04–.10 are gone.

## Fixes from the source document

- **X1:** the spokes use 10.20/16 and 10.21/16. The source reused 10.0/16 and 10.1/16, which collide with the prod and non-prod VCNs on the same DRG.
- **X2:** the transit next hop is a private IP, as described above.
- **X3:** internet egress for spokes goes through NAT, and the Path Analyzer test expects NAT.
- **Dependency loop (Terraform only):** the hub fw subnet's route table is attached with a separate `oci_core_route_table_attachment`, because subnet → route table → NAT → NAT-return table → router IP → subnet would be a cycle.
