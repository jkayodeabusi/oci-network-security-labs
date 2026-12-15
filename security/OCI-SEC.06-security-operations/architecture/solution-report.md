# OCI-SEC.06 · Security operations: logging, alerting, SIEM feed

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.06-security-operations/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | Obattin Inc. (fictional) |
| **The problem** | Obattin's SOC needs network flow evidence, an archive outside the logging service, an alert within minutes when IAM, identity providers, keys or the perimeter change, and an alert for any direct write in the root compartment. |
| **What must stay true** | Five CIS OCI 4.x Events rules and a root-write connector all reach one topic; flow logs kept 90 days and archived to the audit bucket. |
| **Portfolio** | Security · project 6 of 10 |

---

## 1. The business scenario

The SOC found out about a policy change three days after it happened. This project wires the changes that matter straight to an email topic within minutes, keeps network flow evidence next to the audit archive, and optionally feeds everything to Logging Analytics for hunting.

## 2. The journey, step by step

1. An admin creates a throwaway policy in oci-sec-sandbox. Audit records the call.
2. oci-sec-iam-policy-changes matches the event type.
3. Separately, a tag namespace created in root matches the root-write connector's filter.
4. Both land on oci-sec-security-alerts; the SOC gets an email within a few minutes.
5. Meanwhile flow logs from the app and db subnets are archived under logs/.
6. With Logging Analytics on, the SOC runs the saved queries across both.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Tenancy · root compartment (home region)"]
    subgraph g1["oci-sec-spoke-vcn (OCI-SEC.02)"]
      flow["Flow logs app + db<br/>oci-sec-security-logs · 90 d"]
    end
    changes["Admin changes<br/>policy, group, IdP, key, network"]
    audit["Audit<br/>_Audit (root)"]
    events["5 Events rules<br/>CIS OCI 4.x"]
    rootconn["oci-sec-root-write-alerts<br/>POST/PUT/PATCH/DELETE in root"]
    topic["oci-sec-security-alerts<br/>home region"]
    soc["SOC<br/>email within 1–3 min"]
    archive["oci-sec-flow-archive<br/>connector"]
    bucket["oci-sec-audit-logs/logs/<br/>next to audit/ (OCI-SEC.01)"]
    la["oci-sec-soc<br/>Logging Analytics · optional"]
  end
  changes -- "API calls" --> audit
  audit -- "matching event types" --> events
  audit --> rootconn
  events --> topic
  rootconn --> topic
  topic -- "email" --> soc
  flow --> archive
  archive -- "logs/" --> bucket
  bucket -. "audit + flow (optional)" .-> la
```

Colours in the interactive version: **Alerting** (Audit → Events rules / root-write connector → topic → SOC email.), **Evidence** (Flow logs → archive connector → audit bucket; optional Logging Analytics feed.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| Admin changes | — | — | — |
| Audit | — | — | — |
| 5 Events rules | iam-policy-changes, iam-group-changes, idp-changes, vault-key-deletion, network-gateway-changes | — | Event types checked with the console's Validate rule tool |
| oci-sec-root-write-alerts | Catches anything written directly in the root compartment | — | Connector: _Audit (root only) → function-free filter → topic |
| oci-sec-security-alerts | One topic for every security alert | — | Email subscription (confirm it); OCI-SEC.10 adds a webhook |
| SOC | — | — | — |
| Flow logs app + db | — | — | — |
| oci-sec-flow-archive | — | — | — |
| oci-sec-audit-logs/logs/ | — | — | — |
| oci-sec-soc | Search and hunt across audit and flow logs | — | enable_logging_analytics; queries/ folder |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Alerts | Topic, email subscription, five Events rules, root-write connector | The SOC hears about risky changes in minutes |
| 2 · Flow evidence | Log group, flow logs on the spoke subnets, archive connector | Flow logs kept 90 days and archived |
| 3 · SIEM feed (optional) | Logging Analytics log group and connector, saved queries | Search across audit and flow |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| 1 | Create then delete a policy in sandbox | 2 emails from oci-sec-iam-policy-changes | not run yet |
| 2 | Add then remove yourself from oci-sec-auditors | 2 emails from oci-sec-iam-group-changes | not run yet |
| 3 | Create a tag namespace in root | Email from oci-sec-root-write-alerts | not run yet |
| 4 | Edit oci-sec-nsg-app | 2 emails from oci-sec-network-gateway-changes | not run yet |
| 5 | oci-sec-audit-logs → logs/ | Flow-log objects | not run yet |

## 7. Design rules

- Events rules live on the root compartment so they see every compartment.
- If a rule never fires, compare its event types with the console's Validate rule list.
- Logging Analytics is billed after its free tier, so it's off by default.

---

Why it's built this way: [ADR-001](adr-001-events-plus-connector.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
