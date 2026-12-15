# OCI-NET.06 · Troubleshooting with flow logs and Path Analyzer

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.06-troubleshooting-flow-logs/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | When something can't connect, AgbabuLLC's on-call engineer needs evidence in minutes, not a guess. |
| **What must stay true** | Every prod subnet logs ACCEPT and REJECT; the five key paths are saved tests with their expected verdict in the name. |
| **Portfolio** | Network · project 6 of 10 |

---

## 1. The business scenario

Most outage calls at AgbabuLLC start with 'the network is broken' and end with something else. This project gives on-call two kinds of evidence: Path Analyzer, which reads the configuration and says where a path stops, and flow logs, which record what really happened. Five break-it drills teach which evidence points where, including the two cases where both are green because the problem is higher up the stack.

## 2. The journey, step by step

1. Drill 2: someone deletes the app NSG rule. Users say web → app times out.
2. Path Analyzer test 1 now fails, and the hop list names NSG oci-net-prod-nsg-app.
3. The app subnet's flow log shows REJECT 10.0.0.10 → 10.0.1.10:8080: the packet arrived and was dropped.
4. Logging search with data.action = 'REJECT' finds it in seconds. Put the rule back and re-run test 1.
5. Drill 1: remove 0/0 → NAT. Test 4 fails at the route table, and the flow logs show nothing: routing never delivered it.
6. Drills 4 and 5 (LB health path, detached private view) leave Path Analyzer green: when the network evidence is clean, look up the stack.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-prod-vcn · 10.0.0.0/16"]
      subgraph g2["web 10.0.0.0/24"]
        web["web 10.0.0.10<br/>NSG web"]
        flw["flow log web<br/>ACCEPT + REJECT"]
      end
      subgraph g3["app 10.0.1.0/24"]
        app["app 10.0.1.10<br/>NSG app"]
        fla["flow log app<br/>ACCEPT + REJECT"]
      end
      subgraph g4["db 10.0.2.0/24"]
        db["db 10.0.2.10<br/>NSG db"]
        fld["flow log db<br/>ACCEPT + REJECT"]
      end
    end
    lg["oci-net-flow-logs<br/>log group"]
    search["Logging search<br/>data.action = 'REJECT'"]
    la["Logging Analytics<br/>optional · paid"]
    pa["Path Analyzer<br/>5 saved tests"]
    nat["NAT gateway<br/>test 4"]
  end
  internet(("8.8.8.8<br/>test target"))
  web -- "1 · 8080 ✓" --> app
  app -- "2 · 1521 ✓" --> db
  web -. "3 · ✗ db NSG" .-> db
  app -- "4 · via NAT ✓" --> nat
  nat --> internet
  db -. "5 · ✗ no route" .-> internet
  fla --> lg
  flw --> lg
  fld --> lg
  lg --> search
  lg -. "connector (optional)" .-> la
  pa -. "runs tests 1–5" .-> app
```

Colours in the interactive version: **Allowed tests** (Tests 1 and 2: web → app 8080 and app → db 1521.), **Egress test** (Test 4: app → internet through the NAT gateway.), **Denied tests** (Test 3 (db NSG) and test 5 (the db subnet has no internet route).), **Evidence** (Flow logs into one log group, read with Logging search or Logging Analytics; Path Analyzer verdicts.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| web 10.0.0.10 | — | — | — |
| app 10.0.1.10 | — | — | — |
| db 10.0.2.10 | — | — | — |
| flow log web | Records every flow in and out of the web subnet | — | Category all, retention 30 days |
| flow log app | Where a REJECT for 10.0.0.10 → 10.0.1.10:8080 shows up in drill 2 | — | Category all |
| flow log db | — | — | — |
| oci-net-flow-logs | Holds the three flow logs | — | — |
| Logging search | Reads the evidence | — | Filter REJECT on the destination subnet's log |
| Logging Analytics | Saved searches: port scan, lateral movement, rejects over time | — | enable_logging_analytics (off) |
| Path Analyzer | Reads routes, lists and NSGs and says where a path stops | — | Expected verdict in each test name |
| NAT gateway | — | — | — |
| 8.8.8.8 | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Flow logs | Log group oci-net-flow-logs, one flow log per prod subnet | ACCEPT and REJECT evidence |
| 2 · Saved tests | Five Path Analyzer tests with the expected verdict in the name | One-click path checks |
| 3 · Logging Analytics (optional) | Onboarding, LA log group, connector, three saved searches | Trend and threat views |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| 1 | web-to-app-8080 | Reachable | not run yet |
| 2 | app-to-db-1521 | Reachable | not run yet |
| 3 | web-to-db-1521 | Not reachable (db NSG) | not run yet |
| 4 | app-to-internet-443 | Reachable via NAT | not run yet |
| 5 | db-to-internet-443 | Not reachable (no route) | not run yet |

## 7. Design rules

- Flow logs use category all, so both ACCEPT and REJECT are recorded.
- A REJECT on the destination subnet means a list or NSG dropped it; no record at all usually means routing never delivered it.
- Path Analyzer and flow logs prove the network only; drills 4 and 5 are deliberately not network faults.
- Logging Analytics queries use valid syntax (stats, timestats), not bin() (review N16).

---

Why it's built this way: [ADR-001](adr-001-config-plus-traffic-evidence.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
