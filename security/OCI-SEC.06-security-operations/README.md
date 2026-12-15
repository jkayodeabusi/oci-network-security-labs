# OCI-SEC.06 · Security operations: logging, alerting, SIEM feed

AgbabuLLC's SOC needs four things:

1. Network flow evidence.
2. An archive outside the logging service.
3. An alert within minutes when someone changes IAM, identity providers, vault keys or the network perimeter.
4. An alert whenever anything is written directly in the root compartment.

## What you build

- Log group `oci-sec-security-logs`, with flow logs on the spoke subnets (app, db), kept 90 days.
- Connector `oci-sec-flow-archive`: flow logs → `oci-sec-audit-logs/logs/`, next to the audit export.
- ONS topic `oci-sec-security-alerts` (home region), plus an optional email subscription.
- Five **Events rules** on the root compartment (CIS OCI 4.x):

  | Rule | Fires on |
  |---|---|
  | `oci-sec-iam-policy-changes` | create, update or delete policy |
  | `oci-sec-iam-group-changes` | group create, update or delete; add or remove user |
  | `oci-sec-idp-changes` | identity provider or IdP group-mapping changes |
  | `oci-sec-vault-key-deletion` | key or vault scheduled for deletion |
  | `oci-sec-network-gateway-changes` | IGW create/delete; security list, NSG rule or route table changes |

- Connector `oci-sec-root-write-alerts`: `_Audit` (root only) → POST/PUT/PATCH/DELETE → topic.
- Optional: Logging Analytics log group `oci-sec-soc`, fed with all audit and flow logs, plus [queries/](queries/).

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.06-security-operations/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Events rules for named changes, a connector for root writes](architecture/adr-001-events-plus-connector.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-SEC.01 (bucket, compartments) and OCI-SEC.02 (spoke VCN).

## Cost

Events, ONS email, Connector Hub and Logging (up to 10 GB/month) are free at lab volume. Logging Analytics is billed after its free tier, so it's off by default.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # alert_email
terraform init && terraform apply
```

Confirm the email subscription.

## Prove it

| Do this | Expect, within 1–3 minutes |
|---|---|
| Create, then delete, a throwaway policy in `oci-sec-sandbox` | 2 emails from `oci-sec-iam-policy-changes` |
| Add yourself to `oci-sec-auditors`, then remove yourself | 2 emails from `oci-sec-iam-group-changes` |
| Create a tag namespace in the **root** compartment | email from `oci-sec-root-write-alerts` |
| Edit `oci-sec-nsg-app` (add then remove a rule) | 2 emails from `oci-sec-network-gateway-changes` |
| Object storage → oci-sec-audit-logs → `logs/` | flow-log objects |

If a rule never fires, open **Events → Rules → rule → Event types**. The **Validate rule** tool lists the exact event types that service emits, so you can check them against this rule.

## Clean up

`terraform destroy`.

## Fixes from the source document

- **S17:** audit is always on (`_Audit`), so the source's "Enable service log → Audit" step is removed.
- **S18:** `PolicyWriteCount`, `RootCompartmentWriteCount` and `KeyScheduledForDeletionCount` don't exist as metrics. The CIS approach is **Events rules → Notifications**, plus a Connector Hub log rule for root-compartment writes.
- **N16:** queries are written in valid Logging Analytics syntax.
- **Not verified live:** the exact Vault key-deletion event type names (`…schedulekeydeletion.begin`) and whether group changes made inside an identity domain raise the `identitycontrolplane` event types. Use *Validate rule* (above) in your tenancy.
