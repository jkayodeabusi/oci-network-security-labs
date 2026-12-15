# OCI-SEC.05 · Cloud Guard, security zones and vulnerability scanning

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.05-cloud-guard-posture/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | Obattin Inc. (fictional) |
| **The problem** | Obattin wants misconfigurations caught and fixed automatically, production that physically can't be made public, and every server scanned each week. |
| **What must stay true** | A public sandbox bucket is made private without a human; public subnets and unencrypted storage are refused in workloads; weekly host scans. |
| **Portfolio** | Security · project 5 of 10 |

---

## 1. The business scenario

Two near-misses last quarter: a developer made a bucket public to share a file, and a test subnet with public IPs ended up in production. Cloud Guard now fixes the first kind on its own, and a Maximum Security zone refuses the second kind before it exists. Vulnerability Scanning checks every server's ports and CIS settings each Sunday.

## 2. The journey, step by step

1. A developer sets a sandbox bucket's visibility to Public.
2. The configuration detector raises Bucket is public at CRITICAL within about 15 minutes.
3. The responder runs MAKE_BUCKET_PRIVATE in AUTOACTION mode; the bucket is private again.
4. Someone tries a public subnet in oci-sec-workloads: security zone policy violation.
5. On Sunday the host scan reports open ports, CVEs and CIS findings per instance.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Tenancy (home region)"]
    subgraph g1["oci-sec-sandbox"]
      bucket["Sandbox bucket<br/>made public by mistake"]
    end
    subgraph g2["oci-sec-workloads"]
      zone["oci-sec-workloads-zone<br/>Maximum Security"]
      pubsub["Public subnet / Oracle-key bucket<br/>rejected"]
      srv["Instances"]
    end
    cg["Cloud Guard<br/>22 service statements"]
    detector["oci-sec-config-detector<br/>BUCKET_IS_PUBLIC → CRITICAL"]
    responder["oci-sec-responder<br/>MAKE_BUCKET_PRIVATE · AUTOACTION"]
    problem["Problem: Bucket is public<br/>CRITICAL"]
    vss["oci-sec-host-scan<br/>weekly · Sunday"]
    vsst["Scan results<br/>ports, CVEs, CIS"]
  end
  cg --> detector
  bucket -- "config change" --> detector
  detector -- "CRITICAL" --> problem
  problem -- "AUTOACTION" --> responder
  responder -. "make private" .-> bucket
  pubsub -- "✗ zone violation" --> zone
  vss -- "scan" --> srv
  srv --> vsst
```

Colours in the interactive version: **Detect** (Cloud Guard detects; VSS scans every week.), **Auto-fix** (The responder makes the public bucket private on its own.), **Prevent** (The security zone refuses insecure resources in workloads.), **Setup** (Cloud Guard enablement and service policies.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| Cloud Guard | Watches configuration and activity | — | Enabled with Oracle's full list of service read statements |
| oci-sec-config-detector | Clone of Oracle's configuration recipe | — | Bucket is public raised to CRITICAL |
| oci-sec-responder | Fixes the problem without waiting for a human | — | Target oci-sec-sandbox-target in AUTOACTION mode |
| Sandbox bucket | — | — | — |
| Problem: Bucket is public | — | — | — |
| oci-sec-workloads-zone | Refuses insecure resources before they exist | Public subnets, public buckets, public DB access, storage without a vault key | Oracle's Maximum Security recipe |
| Public subnet / Oracle-key bucket | — | — | — |
| oci-sec-host-scan | Port scan STANDARD, agent scan with CIS benchmark MEDIUM | — | Targets oci-sec-scan-workloads and oci-sec-scan-sandbox; 4 service statements |
| Scan results | — | — | — |
| Instances | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Cloud Guard | Enablement, cloned detector and responder recipes, sandbox target in AUTOACTION | Public buckets fixed automatically |
| 2 · Security zone | oci-sec-workloads-zone with the Maximum Security recipe | Insecure resources can't be created |
| 3 · Vulnerability Scanning | Host scan recipe, two targets, service policy | Weekly port, CVE and CIS results |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| 1 | Make a sandbox bucket public | Problem CRITICAL, responder: Make bucket private, succeeded | not run yet |
| 2 | Create a public subnet in workloads | Rejected: security zone policy violation | not run yet |
| 3 | Create a bucket in workloads with an Oracle-managed key | Rejected: vault key required | not run yet |
| 4 | Vulnerability scanning → Host scans (after a Sunday) | Results per instance | not run yet |

## 7. Design rules

- The responder runs in AUTOACTION only on the sandbox target.
- Destroying the Cloud Guard configuration turns Cloud Guard off; set manage_cloud_guard_enablement = false if someone else owns it.
- Security zones refuse at create time, so there's nothing to clean up afterwards.

---

Why it's built this way: [ADR-001](adr-001-autoaction-in-sandbox-only.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
