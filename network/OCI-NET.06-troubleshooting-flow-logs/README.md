# OCI-NET.06 · Troubleshooting with flow logs and Path Analyzer

When something can't connect, AgbabuLLC's on-call engineer needs evidence in minutes, not a guess. This project switches on flow logs for every prod subnet and saves the five diagnostic paths as Path Analyzer tests. It then breaks the network on purpose, five times, so you practise reading the evidence.

## What you build

- Log group `oci-net-flow-logs`, with one flow log per prod subnet (web, app, db). Category **all**, so it captures both ACCEPT and REJECT; retention 30 days.
- Five saved Path Analyzer tests, numbered 1–5, with the expected verdict in each name.
- Optional (`enable_logging_analytics`): Logging Analytics onboarding, a log group `oci-net-flow-la`, and a connector that streams the flow logs into it.
- [queries/](queries/): port-scan, lateral-movement and rejects-over-time searches in valid Logging Analytics syntax.

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.06-troubleshooting-flow-logs/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Path Analyzer and flow logs together, Logging Analytics optional](architecture/adr-001-config-plus-traffic-evidence.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-NET.01, plus OCI-NET.04's three endpoints so the paths have real sources and destinations. Path Analyzer also works with bare IPs.

## Cost

- Flow logs: the first 10 GB/month of Logging ingestion is free, and a lab stays well under that.
- Path Analyzer: no charge.
- Logging Analytics: billed per storage unit after its free tier. Check the [price list](https://www.oracle.com/cloud/price-list/) before onboarding, which is why it's off by default.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
```

## The five break-it drills

Each drill: break it, find the cause from the evidence alone (Path Analyzer verdict + flow log line), fix it, then run the test again.

| # | Break | Symptom | Evidence to find |
|---|---|---|---|
| 1 | Remove `0.0.0.0/0 → NAT` from `oci-net-prod-private-rt` | app can't reach the internet | Test 4 fails at **route table** `oci-net-prod-private-rt` (no matching rule) |
| 2 | Delete the app NSG ingress rule (8080 from web NSG) | web → app times out | Test 1 fails at **NSG** `oci-net-prod-nsg-app`; flow log on app subnet shows `REJECT` 10.0.0.10 → 10.0.1.10:8080 |
| 3 | In OCI-NET.03, delete the rule `10.21.0.0/16 → spoke-b-attach` from `oci-net-drg-rt-from-hub` | spoke-a → spoke-b fails | OCI-NET.03's analysis stops at the **DRG route table** |
| 4 | Change the LB health check path to `/healthz` (OCI-NET.05) | LB backend **Critical** | Backend health shows HTTP 404; nothing in flow logs, because the network is fine. It's the app layer |
| 5 | Detach `oci-net-private-view` from the prod resolver | `db.internal.example.com` NXDOMAIN | Resolver → associated private views is empty; Path Analyzer still passes, because it's DNS, not the network |

Drills 4 and 5 teach the most important lesson: Path Analyzer and flow logs prove the **network**, and when they're green, look up the stack.

## Read a flow log

**Logging → Search**, choose `oci-net-flow-logs`, then filter `data.action = 'REJECT'`. Each record shows source/destination IP and port, protocol, packets, bytes and action. A `REJECT` on the destination subnet's log means a security list or NSG dropped the traffic. No record at all usually means routing never delivered it.

## Clean up

`terraform destroy`. If you onboarded Logging Analytics, it stays onboarded. Off-board it in the console if you don't want it.

## Fixes from the source document

- **N15:** subnet flow logs as written. VCN-level enablement and capture filters exist too, and the console guide mentions them.
- **N16:** `bin()` and `count_distinct()` aren't Logging Analytics commands. The queries use `timestats` and `distinctcount`.
