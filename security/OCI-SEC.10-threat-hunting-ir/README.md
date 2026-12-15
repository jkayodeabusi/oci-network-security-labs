# OCI-SEC.10 · Threat hunting and incident response

At 10:15 on a Tuesday, an alert says a policy was changed by `john.smith` from an unknown IP. This project gives AgbabuLLC's responders four things for that moment:

1. Five hunting queries.
2. A containment script that removes **every** credential type.
3. An evidence script that works without Logging Analytics.
4. An evidence bucket that keeps files unchangeable.

## What you build

- Evidence bucket `oci-sec-incident-<incident_id>`: private, versioning off, and a **7-year retention rule that isn't locked**.
- Optional HTTPS (webhook) subscription on OCI-SEC.06's alert topic, so alerts reach chat or ticketing.
- [queries/](queries/): privilege escalation, external API access, mass deletion, reject spikes, key use after hours.
- [scripts/contain-user.sh](scripts/contain-user.sh): deactivate the user, then delete API keys, auth tokens, customer secret keys, SMTP credentials, OAuth2 client credentials and DB credentials. **Dry run by default.**
- [scripts/collect-evidence.sh](scripts/collect-evidence.sh): every audit event by one principal in a time window → JSON + SHA-256, ready for the evidence bucket.

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.10-threat-hunting-ir/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Response scripts that work without Logging Analytics](architecture/adr-001-scripts-without-la.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-SEC.01 and OCI-SEC.06. OCI-SEC.06 Logging Analytics too, if you want the saved searches. The OCI CLI and `jq` for the scripts.

## Cost

$0 for the bucket at lab size. Logging Analytics, if used, is billed as in OCI-SEC.06.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # incident_id, webhook_url
terraform init && terraform apply
```

## Run the playbook (tabletop)

Create a test user `john.smith` in the Default domain, add an API key and an auth token, and make one policy change as that user. Then:

| Phase | Action |
|---|---|
| Detect | the OCI-SEC.06 email `oci-sec-iam-policy-changes` arrives. Run `queries/01-privilege-escalation.ql` and `02-external-api-access.ql` |
| Contain | `./scripts/contain-user.sh <domain_url> john.smith` (dry run) → read the list → re-run with `--apply` |
| Investigate | `./scripts/collect-evidence.sh <tenancy OCID> john.smith <start> <end>` gives the ordered timeline of every call |
| Preserve | upload the JSON and its `.sha256` to `oci-sec-incident-<id>`. Try to delete it: refused |
| Recover | restore the changed policy from Terraform (re-apply OCI-SEC.01). Find out how the credential leaked. Re-enable the user only after that, with MFA (OCI-SEC.07) and the network source (OCI-SEC.03) |

## Clean up

The bucket's retention rule blocks `terraform destroy` while objects are under hold. Because the rule isn't locked:

1. Delete the rule in the console (**Retention rules → Delete**).
2. Delete the objects.
3. Run `terraform destroy`.

Delete the test user.

## Fixes from the source document

- **N16 (same issue here):** the five queries used `bin()`, `EXTRACT_HOUR()` and SQL-style pipelines. They're rewritten with `stats`, `timestats` and `eval formatDate()`.
- **S24:** the after-hours key query assumes Vault crypto calls show up in Audit under those names. That's unverified, and the query says how to check it first.
- **S25:** containment deleted only API keys. The script covers six credential types and says plainly that the CLI can't revoke live console sessions.
- **S22:** the source asks for a "7-year retention **lock**" on the incident bucket. A lock is permanent, so it's a variable you set deliberately (`evidence_lock_time`), never a default.
