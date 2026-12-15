# OCI-SEC.03 · Federation, dynamic groups and network sources

Three identity problems:

1. AgbabuLLC's staff should sign in with the corporate IdP (Keycloak), not local OCI passwords.
2. Servers and functions need API access without API keys on disk.
3. Automation accounts should work only from the corporate network.

## What you build

| Piece | Terraform | Console |
|---|---|---|
| Keycloak SAML IdP in the Default identity domain, with JIT provisioning and group mapping | n/a | section 3.1 (needs Keycloak's metadata and a live test login) |
| Dynamic group `oci-sec-workload-instances`: every instance in `oci-sec-workloads` | ✓ | 3.2 |
| Dynamic group `oci-sec-ir-functions`: Functions in `oci-sec-security` (used by OCI-SEC.10) | ✓ | 3.2 |
| Policy: instances read **only `app-*` secrets** and use keys; IR functions may stop instances and edit NSGs | ✓ | 3.2 |
| Network source `oci-sec-corp-network`: corporate egress ranges plus the hub VCN | ✓ | 3.3 |
| Group `oci-sec-api-operators` whose rights apply **only** from that network source | ✓ | 3.3 |

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.03-federation-dynamic-groups/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Instance principals with name-scoped policies, not API keys](architecture/adr-001-instance-principals.md) and [threat notes](architecture/threat-notes.md)

## Needs

- OCI-SEC.01, and OCI-SEC.02 (the hub VCN for the network source's virtual list).
- For federation: a Keycloak (or any SAML 2.0 IdP) you control. A local Keycloak in Docker is fine for the lab: `docker run -p 8443:8443 quay.io/keycloak/keycloak start-dev`.

## Cost

$0.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # corp_public_cidrs
terraform init && terraform apply
```

## Prove it

1. **Instance principal, no keys:** launch any instance in `oci-sec-workloads` and run:
   ```bash
   oci secrets secret-bundle get --secret-id <app-db-password OCID> --auth instance_principal   # works (OCI-SEC.04 secret)
   oci os ns get --auth instance_principal                                                       # works
   ```
   `~/.oci` doesn't exist on that instance.
2. **Least privilege:** create a secret named `other-secret` in `oci-sec-security`, then fetch it the same way. You get **NotAuthorizedOrNotFound**, because of the `target.secret.name = /app-*/` condition.
3. **Network source:** add a test user to `oci-sec-api-operators`. `oci compute instance list -c <workloads>` works from a corporate IP and fails from anywhere else (for example a phone hotspot).
4. **Federation:** sign out, choose the Keycloak IdP on the sign-in page, and sign in as a Keycloak user in group `oci-admins`. The user appears in the domain and in `oci-sec-auditors` (JIT mapping).

## Clean up

`terraform destroy`. Delete the IdP in the console, and switch off **Show on login page** first.

## Fixes from the source document

- **S9:** in identity-domain tenancies, federation is a **SAML IdP inside the domain**, with JIT provisioning and group mapping. The old "Federation → IDCS product type" path doesn't apply.
- **S10:** a network source **restricts** where a call may come from. It doesn't "require MFA" for calls outside it.
- Instance access to secrets is narrowed to `app-*` names, instead of `read secret-family` on the whole compartment.
