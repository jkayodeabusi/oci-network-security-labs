# OCI-SEC.01 · Secure landing zone

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.01-secure-landing-zone/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | Before anything else exists, AgbabuLLC needs compartment boundaries that make least privilege enforceable, admin groups with no standing members, ownership tags, and every audit event kept for a year. |
| **What must stay true** | Four sibling compartments; five groups with 0 members; one policy per group scoped by compartment OCID; audit events exported to a bucket with lifecycle rules. |
| **Portfolio** | Security · project 1 of 10 |

---

## 1. The business scenario

AgbabuLLC is opening its OCI tenancy. Every later project lands in one of four compartments, so the boundaries have to be right first. The source design nested them, which would have let a grant on security cascade into network, workloads and sandbox (review S1). Here they are siblings, each admin group gets one policy that names one compartment, and the audit trail leaves the logging service for a bucket the SOC controls.

## 2. The journey, step by step

1. Five admin groups exist, and none has members. Access is granted per task, not held permanently.
2. Each group's policy names one compartment by OCID. Because the compartments are siblings, nothing cascades.
3. Every API call in the tenancy is an audit event in _Audit_Include_Subcompartment.
4. The connector copies them to oci-sec-audit-logs under audit/ every few minutes.
5. Lifecycle rules archive them at 90 days and delete at 365; OCI-SEC.09 adds a retention rule so nobody can delete them early.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Tenancy · root compartment (home region)"]
    subgraph g1["oci-sec-security"]
      connector["oci-sec-audit-connector"]
      bucket["oci-sec-audit-logs<br/>NoPublicAccess · versioning off"]
      lifecycle["Lifecycle rules<br/>archive 90 d · delete 365 d"]
      svcpol["Service policies<br/>objectstorage + connector"]
      secc["vault, keys, Cloud Guard<br/>later projects"]
    end
    subgraph g2["oci-sec-network"]
      netc["network<br/>VCNs, DRG, LB, DNS"]
    end
    subgraph g3["oci-sec-workloads"]
      wlc["workloads<br/>security zone in .05"]
    end
    subgraph g4["oci-sec-sandbox"]
      sbc["sandbox<br/>no prod data"]
    end
    groups["5 admin groups<br/>0 members each"]
    policies["5 group policies<br/>root · by compartment OCID"]
    breakglass["break-glass<br/>manage all · 0 members"]
    tags["oci-sec-tags<br/>Environment · Owner · ManagedBy"]
    audit["Audit service<br/>_Audit_Include_Subcompartment"]
  end
  groups -- "one each" --> policies
  groups -- "includes" --> breakglass
  policies -- "network-admins" --> netc
  policies -- "workload-admins" --> wlc
  policies -- "security-admins" --> secc
  audit -- "every API call" --> connector
  connector -- "audit/" --> bucket
  bucket --> lifecycle
  svcpol -.-> lifecycle
```

Colours in the interactive version: **Who can do what** (Five empty groups, one policy each, each policy naming one compartment by OCID.), **Audit export** (Audit → connector → oci-sec-audit-logs/audit/ → archive at 90 days, delete at 365.), **Tags and service policies** (Cost and ownership tags; the service policies that let lifecycle and the connector work.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| 5 admin groups | security-admins, network-admins, workload-admins, auditors, break-glass | Standing admin rights | Created with no members; people are added per task and reviewed in OCI-SEC.07 |
| 5 group policies | One policy per group, each naming only its compartment | A network admin touching vaults, a workload admin listing vaults | Compartments named by OCID, so the policies stay correct under a parent compartment |
| break-glass | Emergency access, empty unless there's an emergency | — | Membership is checked by OCI-SEC.07's access review |
| oci-sec-tags | Cost-tracking and ownership tags | — | Environment is a cost-tracking tag: prod | nonprod | sandbox |
| Audit service | Every API call in the tenancy | — | Connector source is set explicitly to the root log (review S5) |
| oci-sec-audit-connector | Copies audit events to Object Storage | — | Source _Audit_Include_Subcompartment in root → target bucket, prefix audit/ |
| oci-sec-audit-logs | The audit archive the SOC owns | Public reads | Versioning off so OCI-SEC.09 can add a retention rule (review S3); OCI-SEC.04 key optional |
| Lifecycle rules | Keeps a year of audit for cents | — | Needs the Object Storage service policy (review S4) |
| Service policies | Lets lifecycle rules and the connector act on the bucket | — | — |
| network | — | — | — |
| workloads | — | — | — |
| sandbox | — | — | — |
| vault, keys, Cloud Guard | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Compartments, groups, policies, tags | Four sibling compartments, five groups, five policies, the tag namespace | A tenancy where least privilege is enforceable |
| 2 · Audit export | Bucket, lifecycle rules, service policies, connector | A year of audit events outside the logging service |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| A | Identity → Compartments | Four oci-sec-* compartments side by side, not nested | not run yet |
| B | Domains → Default → Groups | Five oci-sec-* groups, 0 members each | not run yet |
| C | Object storage → oci-sec-audit-logs (after ~5 min) | Objects under audit/ | not run yet |
| D | As a workload admin: oci kms management vault list -c &lt;security&gt; | Empty list or NotAuthorizedOrNotFound | not run yet |

## 7. Design rules

- Sibling compartments, never a nested chain: grants inherit downward (review S1).
- Groups start empty; the break-glass group is checked in every access review.
- Policies name compartments by OCID.
- Versioning stays off so a retention rule can be added later (review S3).
- The connector source names the root audit log explicitly (review S5).

---

Why it's built this way: [ADR-001](adr-001-sibling-compartments.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
