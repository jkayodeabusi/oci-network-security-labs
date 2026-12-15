# OCI-NET.10 · Data-centre migration and DNS cutover

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.10-migration-cutover/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | AgbabuLLC moves its customer portal from the data centre to OCI with a temporary sync tunnel, a parallel run, a DNS switch with a one-apply rollback, and go/no-go gates a script can check. |
| **What must stay true** | DNS changes are one terraform apply each way; cutover happens only on GO; temporary resources are tagged and removed by their date. |
| **Portfolio** | Network · project 10 of 10 |

---

## 1. The business scenario

Cutover night is where migrations fail. AgbabuLLC's plan: lower the TTL a week ahead, keep a temporary IPSec tunnel for data sync and a parallel run, point www at on-prem explicitly the day before, then switch with one variable. Four alarms are the gates, and a script turns their state into GO or NO-GO. If any gate fires after the switch, the rollback is the same variable set back.

## 2. The journey, step by step

1. A week out, TTL drops to 60. The day before, www is pinned to the on-prem IP explicitly.
2. Data syncs over the temporary tunnel, and on-prem users test the OCI app in a parallel run.
3. At T-0 the script reads the gates: backends healthy, no 5xx, p95 under 800 ms, tunnel up. GO.
4. www_override_ip is cleared and applied: www now answers with the OCI load balancer.
5. If a gate fires in the first hour, the script says NO-GO and the same variable puts www back on-prem.
6. After seven stable days, the migration VPN is removed and the leftover query returns nothing.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["On-premises data centre"]
    onapp["Portal (on-prem)<br/>today's www"]
    onsync["Data sync source<br/>192.168.50.0/24"]
    cpe["oci-net-migration-cpe<br/>Temporary=true"]
  end
  subgraph g1["Region · uk-london-1 (OCI)"]
    dns["www (OCI-NET.05)<br/>www_ttl 300 → 60"]
    lb["oci-net-prod-lb"]
    app["App tier<br/>OCI-NET.04 endpoints"]
    gates["Gate alarms<br/>backends · 5xx · p95 · tunnel"]
    check["cutover-check.sh<br/>GO / NO-GO"]
    ons["oci-net-alerts"]
    vpn["oci-net-migration-vpn<br/>static · RemoveAfter"]
    drg["oci-net-shared-drg"]
    resq["Resource query<br/>freeformTags.Temporary"]
  end
  users(("Customers"))
  users -- "resolve www" --> dns
  dns -. "T-1: www → on-prem" .-> onapp
  dns -- "T-0: www → LB" --> lb
  lb --> app
  onsync --> cpe
  cpe -- "IPSec (sync + parallel run)" --> vpn
  vpn --> drg
  drg -- "parallel run" --> app
  lb -- "metrics" --> gates
  vpn -. "TunnelState" .-> gates
  gates --> check
  gates -- "FIRING" --> ons
  check -. "NO-GO → www back to on-prem" .-> dns
  resq -. "find leftovers" .-> vpn
```

Colours in the interactive version: **Today** (www → the on-prem portal, set explicitly the day before so T-0 is a single change.), **After cutover** (www → OCI load balancer → app tier.), **Migration sync** (On-prem → temporary CPE → migration VPN → DRG → app tier, for data sync and the parallel run.), **Gates** (Four alarms; cutover-check.sh turns their state into GO or NO-GO.), **Rollback** (Any gate firing → www_override_ip set back to on-prem; resolvers follow within 60 s.), **Clean-up** (A resource query finds anything still tagged Temporary.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| Customers | — | — | — |
| Portal (on-prem) | — | — | — |
| Data sync source | — | — | — |
| oci-net-migration-cpe | Separate CPE for the temporary tunnel (review N25) | — | Tags Temporary, RemoveAfter, Purpose=migration |
| www (OCI-NET.05) | The switch | — | OCI-NET.05 www_ttl and www_override_ip |
| oci-net-prod-lb | — | — | — |
| App tier | — | — | — |
| Gate alarms | oci-net-gate-lb-backends-healthy, -gate-lb-5xx-rate, -gate-lb-p95-latency, -gate-migration-tunnel | — | UnHealthyBackendServers > 0; 5xx > 5 in 5 min; BackendTimeFirstByte p95 > 800 ms; TunnelState == 0 |
| cutover-check.sh | Reads the gate alarms' status | — | Exit 0 = GO, 1 = NO-GO |
| oci-net-alerts | — | — | — |
| oci-net-migration-vpn | — | — | — |
| oci-net-shared-drg | — | — | — |
| Resource query | Finds leftovers after T+7 | — | query all resources where (freeformTags.key = 'Temporary') |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · T-7: lower TTL | OCI-NET.05 www_ttl = 60 | Resolvers will follow a change within a minute |
| 2 · Migration VPN | Separate CPE, static IPSec, temporary tags | Sync and a parallel run over a private path |
| 3 · Gates | Four gate alarms and scripts/cutover-check.sh | A yes/no answer for go-live |
| 4 · T-0: cutover | OCI-NET.05 www_override_ip = "" (www → LB) | Traffic on OCI; rollback is one apply |
| 5 · T+7: tidy up | TTL back to 300, enable_migration_vpn = false, leftover query | Nothing temporary left |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | ./scripts/cutover-check.sh &lt;compartment&gt; | GO while backends are healthy | not run yet |
| B | Stop the app endpoint, re-run | NO-GO, exit 1 | not run yet |
| C | Rehearsal with your own domain: switch, dig, roll back, dig | Answers follow within the TTL | not run yet |
| D | Resource query for Temporary tags after T+7 | No results | not run yet |

## 7. Design rules

- The migration VPN has its own CPE: OCI may refuse a second IPSec connection on the same CPE and DRG (review N25).
- Gates are alarms, not charts, so a script can decide.
- Every DNS change, including rollback, is one terraform apply on OCI-NET.05.
- Temporary resources carry Temporary and RemoveAfter tags.

---

Why it's built this way: [ADR-001](adr-001-dns-switch-with-gates.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
