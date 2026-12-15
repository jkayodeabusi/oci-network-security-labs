# OCI-SEC.05 · Cloud Guard, security zones and vulnerability scanning

AgbabuLLC wants misconfigurations caught and fixed automatically, production that physically can't be made public, and every server scanned each week.

## What you build

- **Cloud Guard**, enabled, with Oracle's full list of 22 service read statements.
- `oci-sec-config-detector`: a clone of Oracle's configuration recipe, with **BUCKET_IS_PUBLIC raised to CRITICAL**.
- `oci-sec-responder`: a clone of Oracle's responder recipe, with **MAKE_BUCKET_PRIVATE** enabled.
- Target `oci-sec-sandbox-target`, using the config, activity and threat detectors plus the responder in **AUTOACTION** mode. A public bucket is made private without waiting for a human.
- **Security zone** `oci-sec-workloads-zone` with Oracle's **Maximum Security** recipe. It denies public subnets, public buckets, public DB access, and storage without a vault key.
- **Vulnerability Scanning**: recipe `oci-sec-host-scan` (port scan STANDARD, agent scan with CIS benchmark MEDIUM, weekly on Sunday), targets `oci-sec-scan-workloads` and `oci-sec-scan-sandbox`, and the 4 service statements.

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.05-cloud-guard-posture/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Auto-remediation in the sandbox, prevention in workloads](architecture/adr-001-autoaction-in-sandbox-only.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-SEC.01. Run it in the home region, because Cloud Guard reports there.

## Cost

Cloud Guard, security zones and VSS host scanning are free. You pay only for the instances being scanned.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
```

If Cloud Guard is already on in your tenancy and someone else manages it, set `manage_cloud_guard_enablement = false`. Destroying the configuration resource would turn Cloud Guard **off**.

## Prove it

| Test | Expected |
|---|---|
| Make a bucket in `oci-sec-sandbox` public (Edit visibility → Public) | Within ~15 min: Cloud Guard → Problems: **Bucket is public**, CRITICAL. The responder runs, and the bucket is private again. Responder activity shows *Make bucket private*, succeeded |
| Create a **public** subnet in any VCN in `oci-sec-workloads` | rejected: *security zone policy violation* |
| Create a bucket in `oci-sec-workloads` with an Oracle-managed key | rejected: the zone requires a vault key |
| After a Sunday: Vulnerability scanning → Host scans | results per instance in workloads/sandbox, with open ports and CVEs |

## Clean up

1. `terraform destroy`. The security zone goes first, then the target and recipes, then Cloud Guard is disabled if this project enabled it.
2. A security zone blocks some *deletions* too (for example, removing a vault key from a bucket). Destroy the zone before any project whose clean-up would violate it.

## Fixes from the source document

- **S14:** port scan levels are NONE, LIGHT and STANDARD. There's no "FULL (all 65535)".
- **S15:** the Maximum Security zone sits on `oci-sec-workloads`, so OCI-SEC.09's default Always Free (public) ADB goes to `oci-sec-sandbox` instead.
- **S16:** Cloud Guard's service policies are added, along with the Activity and Threat detector recipes the source left out.
- The auto-remediation target is on `oci-sec-sandbox`, where the break-it test runs. A security zone may also register its compartment with Cloud Guard, so the custom target avoids `oci-sec-workloads` to keep one target per compartment. **Not verified live.**
