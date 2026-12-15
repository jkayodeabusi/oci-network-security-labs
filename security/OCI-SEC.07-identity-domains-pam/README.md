# OCI-SEC.07 · Identity domains and privileged access

AgbabuLLC's auditors asked three questions:

1. Does every human use MFA?
2. Do admin sessions expire quickly?
3. Can you prove who holds admin rights, and that nobody has a dormant admin account?

## Why this project is mostly console

MFA enforcement, session settings and sign-on policies decide whether **anyone** can sign in, you included. Oracle warns that a wrong sign-on policy can lock every administrator out. So these are changed by hand, one at a time, with a second browser session kept open as the escape route. Terraform here only **reads**: it finds the Default domain and lists privileged-group members.

## What you build

| Piece | How |
|---|---|
| MFA factors (TOTP via Oracle Mobile Authenticator, FIDO2 security key, backup bypass codes) | console 7.2 |
| Session duration 480 → 60 min for the console | console 7.3 |
| A sign-on rule: admin groups must use MFA with a 15-minute re-auth window | console 7.4 |
| Quarterly access review evidence | [scripts/export-privileged-members.sh](scripts/export-privileged-members.sh), plus `terraform output privileged_members` |
| Dormant admin report (no sign-in for 90 days) | [scripts/dormant-admins.sh](scripts/dormant-admins.sh) |

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.07-identity-domains-pam/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Sign-on settings by hand, Terraform read-only](architecture/adr-001-console-for-sign-on.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-SEC.01 (groups). An identity domain admin for the console steps. The OCI CLI and `jq` for the scripts.

## Cost

$0. MFA and sign-on policies are included in the free identity domain type.

## Deploy (read-only part)

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
terraform output default_domain_url
terraform output privileged_members
```

## Prove it

1. Sign in as a test user in `oci-sec-security-admins` from a private window. MFA enrolment is required, then a TOTP prompt.
2. Leave the console idle for 61 minutes. You're signed out.
3. `./scripts/export-privileged-members.sh <domain_url>` writes `access-review-YYYY-MM-DD.csv`. `oci-sec-break-glass` must have no rows.
4. `./scripts/dormant-admins.sh <domain_url> 90` lists privileged users with no sign-in for 90 days, which is your deactivation list.

## Clean up

Turn off the rule you added in 7.4 before you delete test users. Nothing in Terraform needs destroying, because it only reads.

## Fixes from the source document

- **S19:** sign-on rules are evaluated **priority 1 first**, and evaluation stops at the first match. The source said a higher number means higher priority. New domains already ship *Security Policy for OCI Console* with MFA rules: add yours there, above the catch-all, rather than building a competing policy.
- A break-glass path is kept: a local admin account that isn't federated and has its own FIDO2 key, excluded from the new rule. That way a broken rule can be fixed.
- The source's access review was "look at the group page". The scripts make it a dated, signable CSV.
- The scripts call `oci identity-domains` commands, whose names were checked against the OCI CLI 3.98 reference. They weren't run against a live domain.
