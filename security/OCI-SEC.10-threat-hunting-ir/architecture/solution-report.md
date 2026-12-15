# OCI-SEC.10 · Threat hunting and incident response

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.10-threat-hunting-ir/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | At 10:15 on a Tuesday, an alert says a policy was changed by john.smith from an unknown IP. AgbabuLLC's responders need hunting queries, containment that removes every credential type, evidence collection, and somewhere to keep evidence unchanged. |
| **What must stay true** | Containment is a dry run first; evidence is JSON + SHA-256; the evidence bucket has a 7-year retention rule (not locked). |
| **Portfolio** | Security · project 10 of 10 |

---

## 1. The business scenario

Detection is OCI-SEC.06's job. This project is what happens next: the responder hunts with five saved queries, removes every credential the account holds, pulls an ordered timeline of everything it did, stores that evidence where it can't be changed, and restores the policy from Terraform.

## 2. The journey, step by step

1. john.smith's stolen API key changes a policy from an unknown IP.
2. oci-sec-iam-policy-changes fires; the responder gets the email.
3. They run the privilege-escalation and external-API-access hunts.
4. contain-user.sh lists what it will remove (dry run), then --apply deactivates the user and deletes every credential.
5. collect-evidence.sh pulls every call john.smith made in the window, with a SHA-256.
6. The JSON and its hash go into the incident bucket; deleting them is refused.
7. The policy is restored from Terraform. The user comes back only with MFA and the network source.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Tenancy"]
    policy["Changed policy"]
    audit["Audit"]
    events["oci-sec-iam-policy-changes<br/>OCI-SEC.06"]
    topic["oci-sec-security-alerts<br/>email + webhook"]
    responder["Responder"]
    hunt["queries/<br/>5 hunts"]
    contain["contain-user.sh<br/>dry run → --apply"]
    collect["collect-evidence.sh<br/>JSON + SHA-256"]
    evidence["oci-sec-incident-{id}<br/>retention 7 years · not locked"]
    recover["Re-apply OCI-SEC.01<br/>+ MFA, network source"]
  end
  attacker["john.smith (stolen key)<br/>unknown IP"]
  attacker -- "change" --> policy
  policy --> audit
  audit --> events
  events --> topic
  topic --> responder
  responder -- "detect" --> hunt
  hunt -- "contain" --> contain
  contain -- "investigate" --> collect
  collect -- "preserve" --> evidence
  evidence -- "recover" --> recover
```

Colours in the interactive version: **Detect** (Policy change → audit → Events rule → topic → responder.), **Hunt** (Five saved queries.), **Contain** (Disable the user and remove every credential type.), **Investigate and preserve** (Timeline JSON + hash into the retention-locked bucket.), **Recover** (Restore from Terraform, then re-enable with MFA and a network source.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| john.smith (stolen key) | — | — | — |
| Changed policy | — | — | — |
| Audit | — | — | — |
| oci-sec-iam-policy-changes | — | — | — |
| oci-sec-security-alerts | Alert reaches the responder | — | Optional HTTPS subscription to chat or ticketing |
| Responder | — | — | — |
| queries/ | Privilege escalation, external API access, mass deletion, reject spikes, key use after hours | — | — |
| contain-user.sh | Deactivate user; delete API keys, auth tokens, customer secret keys, SMTP, OAuth2 and DB credentials | Every credential type, not just the API key | — |
| collect-evidence.sh | Every audit event by one principal in a window | — | Works without Logging Analytics |
| oci-sec-incident-{id} | Evidence that can't be changed or deleted | Deleting or overwriting evidence | Private, versioning off, retention rule |
| Re-apply OCI-SEC.01 | Restore the policy from code | — | Re-enable the user only with MFA (SEC.07) and the network source (SEC.03) |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Alert path | Optional webhook subscription on OCI-SEC.06's topic | Alerts reach chat or ticketing |
| 2 · Hunting queries | queries/ (Logging Analytics, OCI-SEC.06) | Five ready hunts |
| 3 · Containment | scripts/contain-user.sh (dry run by default) | Every credential type removed |
| 4 · Evidence | scripts/collect-evidence.sh, evidence bucket with retention | A hashed timeline nobody can change |
| 5 · Recover | Re-apply OCI-SEC.01; MFA and network source before re-enabling | Back to the known state |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| Detect | OCI-SEC.06 email + queries 01 and 02 | The change and the unknown IP | not run yet |
| Contain | ./scripts/contain-user.sh &lt;domain&gt; john.smith [--apply] | List, then every credential removed | not run yet |
| Investigate | ./scripts/collect-evidence.sh … | Ordered timeline + .sha256 | not run yet |
| Preserve | Delete the evidence object | Refused | not run yet |
| Recover | Re-apply OCI-SEC.01 | Policy back to code | not run yet |

## 7. Design rules

- Containment removes every credential type; an API key alone isn't enough.
- The containment script is a dry run unless you pass --apply.
- The evidence retention rule isn't locked; lock it only for a real incident.

---

Why it's built this way: [ADR-001](adr-001-scripts-without-la.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
