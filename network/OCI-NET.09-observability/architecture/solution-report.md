# OCI-NET.09 · Network observability

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.09-observability/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | Obattin Inc. (fictional) |
| **The problem** | Obattin's NOC wants to know about a broken tunnel or a dead backend before customers do, and a scheduled way to prove the important paths still work. |
| **What must stay true** | Tunnel down, unhealthy backends and 5xx spikes page the NOC within minutes; every saved path test is re-run on a schedule. |
| **Portfolio** | Network · project 9 of 10 |

---

## 1. The business scenario

The NOC has been learning about outages from customers. This project adds the alarms that matter for this network (tunnel state, backend health, 5xx), a flow log on the one subnet every transit flow crosses, and a script that re-runs every saved Path Analyzer test from cron or a pipeline, because Path Analyzer itself has no scheduler (review N24).

## 2. The journey, step by step

1. Without a real peer, both tunnels report TunnelState 0.
2. After 5 minutes oci-net-vpn-tunnel-down goes to FIRING.
3. The topic emails the NOC. Stop the app backend and lb-unhealthy-backends does the same.
4. Each morning the script re-runs every saved test and prints its verdict next to the expected one.
5. Transit flows are logged on the hub inspection subnet, because a DRG can't have a flow log.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-hub · fw subnet"]
      hubfl["hub fw subnet flow log<br/>all transit crosses here"]
    end
    vpn["oci-net-ipsec-vpn<br/>TunnelState"]
    lb["oci-net-prod-lb<br/>backends, 5xx"]
    nlb["oci-net-nlb-db<br/>backends"]
    mon["Monitoring<br/>oci_vpn · oci_lbaas · oci_nlb"]
    alarms["4 alarms<br/>trigger delay 5 min"]
    ons["oci-net-alerts<br/>email subscription"]
    noc["NOC on-call"]
    lg["oci-net-flow-logs<br/>from OCI-NET.06"]
    sch["Connector<br/>optional"]
    la["Logging Analytics<br/>optional · paid"]
    script["run-path-tests.sh<br/>daily from cron / CI"]
    pa["Path Analyzer<br/>saved tests"]
    viz["Network visualizer<br/>topology"]
  end
  vpn --> mon
  lb -- "metrics" --> mon
  nlb --> mon
  mon --> alarms
  alarms -- "FIRING" --> ons
  ons -- "email" --> noc
  hubfl --> lg
  lg -.-> sch
  sch -.-> la
  script -- "re-run, read verdict" --> pa
```

Colours in the interactive version: **Alerting** (Metrics → Monitoring → four alarms → topic → NOC email.), **Evidence** (Transit flow log, optional Logging Analytics, scheduled Path Analyzer re-runs, the topology view.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| hub fw subnet flow log | Transit evidence (DRGs can't have flow logs, review N22) | — | Flow log on oci-net-hub-fw-subnet in oci-net-flow-logs |
| oci-net-ipsec-vpn | — | — | — |
| oci-net-prod-lb | — | — | — |
| oci-net-nlb-db | — | — | — |
| Monitoring | Collects the service metrics | — | Namespaces oci_vpn, oci_lbaas, oci_nlb |
| 4 alarms | vpn-tunnel-down, lb-unhealthy-backends, lb-5xx, nlb-unhealthy-backends | — | TunnelState[1m].max() == 0 (review N23: a metric, not audit events) |
| oci-net-alerts | — | — | — |
| NOC on-call | — | — | — |
| oci-net-flow-logs | — | — | — |
| Connector | — | — | — |
| Logging Analytics | — | — | — |
| run-path-tests.sh | Re-runs every saved Path Analyzer test and prints the verdicts (review N24) | — | oci vn-monitoring path-analysis get-path-analysis-persisted → work-request-result list |
| Path Analyzer | — | — | — |
| Network visualizer | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Transit flow log | Flow log on the hub fw subnet | Evidence for every transit flow |
| 2 · Topic | oci-net-alerts and an email subscription | A place for alarms to go |
| 3 · Alarms | Tunnel down, LB and NLB unhealthy backends, LB 5xx | The NOC hears first |
| 4 · Logging Analytics (optional) | Connector + LA log group (plus firewall logs) | Searchable history |
| 5 · Scheduled checks | scripts/run-path-tests.sh from cron or CI | Daily proof that the paths still match |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | No VPN peer | oci-net-vpn-tunnel-down Firing within ~5 min; email arrives | not run yet |
| B | Stop oci-net-zpr-app | oci-net-lb-unhealthy-backends fires, clears after restart | not run yet |
| C | ./scripts/run-path-tests.sh &lt;compartment&gt; | Every saved test with its verdict | not run yet |
| D | Network Command Center → Network visualizer | VCNs, DRG attachments and the RPC | not run yet |

## 7. Design rules

- DRGs can't have flow logs; the hub inspection subnet sees every transit flow (review N22).
- Tunnel health is the TunnelState metric, not audit events (review N23).
- Path Analyzer has no scheduler; saved tests are re-run by script (review N24).
- The result JSON format isn't documented, so the script searches it for reachability fields.

---

Why it's built this way: [ADR-001](adr-001-metric-alarms-and-scripted-checks.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
