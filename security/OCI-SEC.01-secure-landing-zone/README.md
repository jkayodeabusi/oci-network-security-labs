# OCI-SEC.01 · Secure landing zone

Before anything else exists, AgbabuLLC needs compartment boundaries that make least privilege enforceable. It also needs five admin groups with no standing members, tags for cost and ownership, and every audit event kept for a year.

## What you build

```
 tenancy (or parent_compartment_ocid)
 ├── oci-sec-security    vault, keys, Cloud Guard, audit export
 ├── oci-sec-network     VCNs, DRG, LB, DNS
 ├── oci-sec-workloads   compute, databases (security zone in OCI-SEC.05)
 └── oci-sec-sandbox     dev/test, no production data

 groups (0 members): oci-sec-security-admins · network-admins · workload-admins · auditors · break-glass
 policies (root): one per group, scoped by compartment OCID
 tags: oci-sec-tags.Environment (cost-tracking: prod|nonprod|sandbox) · Owner · ManagedBy
 audit: _Audit_Include_Subcompartment ─▶ connector oci-sec-audit-connector ─▶ bucket oci-sec-audit-logs/audit/
        lifecycle: archive at 90 days, delete at 365
```

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.01-secure-landing-zone/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Four sibling compartments instead of a nested chain](architecture/adr-001-sibling-compartments.md) and [threat notes](architecture/threat-notes.md)

## Needs

- A tenancy admin to run this once. Groups, policies, tags and compartments are IAM objects, created in the **home region** (`home_region`).
- Identity-domain tenancies (anything created since 2023): the groups land in the **Default** domain, which is the one policies name without a domain prefix.

## Cost

$0. Compartments, IAM, tags and Connector Hub are free. Object Storage for a year of audit logs in a lab is a few cents, and Archive tier is cheaper again.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
```

## Prove it

| Check | Expected |
|---|---|
| Identity → Compartments | the four `oci-sec-*` side by side under the parent, not nested |
| Domains → Default → Groups | five `oci-sec-*` groups, **0 members** each |
| Policies (root) | `oci-sec-<group>-policy` ×5, plus the Object Storage service and connector policies |
| After ~5 min: Object storage → oci-sec-audit-logs | objects under `audit/` |
| Add a test user to `oci-sec-workload-admins`; as that user run `oci kms management vault list -c <security OCID>` | empty list or **NotAuthorizedOrNotFound**: workload admins can *use* keys but not list vaults |

## Switches other projects flip here

| Variable | Set by | Effect |
|---|---|---|
| `audit_bucket_kms_key_id` | OCI-SEC.04 | audit bucket encrypted with your vault key |
| `audit_retention_days = 365` | OCI-SEC.09 | objects can't be deleted for a year |
| `audit_retention_lock_time` | you, deliberately | ⚠️ makes that rule **permanent** at that time. Leave it null in a lab |

## Clean up

`terraform destroy`. Compartments are created with `enable_delete = true`, but OCI deletes compartments slowly and only once they're empty. Destroy every other OCI-SEC project first. The bucket must be empty, so delete the `audit/` objects first; you can't while a retention rule holds them.

## Fixes from the source document

- **S1:** sibling compartments, not a nested chain. Nested compartments inherit grants downward, so "security admins manage vaults in oci-sec-security" also covered network, workloads and sandbox.
- **S2:** one visibility setting, `NoPublicAccess`. The source's "4 checkboxes" is AWS S3 wording.
- **S3:** versioning **off**, because a retention rule (OCI-SEC.09) can't be added to a versioned bucket.
- **S4:** the Object Storage service policy that lifecycle rules need.
- **S5:** the connector reads `_Audit_Include_Subcompartment` in the root compartment explicitly. "Leave blank" doesn't select audit logs.
- `manage audit-events` grants nothing beyond `read`, per Oracle's audit policy reference, so the security admins get `read audit-events`.
- Policies name compartments by OCID, so they stay correct if you use a parent compartment.
