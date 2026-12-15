# Deploying a project

Every project folder has its own `terraform/` root module and its own state. Projects find what earlier ones built **by display name**, so they share no state and no remote-state wiring. Pick one of the two routes below per project, and stick with it for that project's whole life.

## Route A: Terraform CLI (or Cloud Shell)

Cloud Shell already has Terraform and the OCI CLI authenticated as you. Locally you need:

- Terraform ≥ 1.5.
- The OCI CLI, configured with `oci setup config`. This writes `~/.oci/config` and an API key.
- `jq`, for the scripts.

```bash
cd network/OCI-NET.01-vcn-foundation/terraform
cp terraform.tfvars.example terraform.tfvars    # fill in tenancy_ocid, region, compartment_ocid, ...
terraform init
terraform plan -out tfplan
terraform apply tfplan
```

To use a profile other than `DEFAULT` from `~/.oci/config`, set `config_file_profile = "<name>"`.

## Route B: OCI Resource Manager (no local tools)

1. Zip the **contents** of the project's `terraform/` folder. The `.tf` files must sit at the root of the zip, not inside a folder.
   ```bash
   cd security/OCI-SEC.01-secure-landing-zone/terraform && zip -r ../oci-sec-01.zip . -x '.terraform/*' '*.tfstate*' '*.tfvars'
   ```
   On Windows: select the files inside `terraform/` → right-click → **Compress to ZIP file**.
2. **Developer services → Resource Manager → Stacks → Create stack** → *My configuration* → **.Zip file** → upload.
3. Terraform version: **1.5.x**. The labs are written to run on it.
4. Variables: Resource Manager fills `tenancy_ocid`, `region` and `compartment_ocid` itself. Type in the rest, most importantly `home_region` for every security project and for OCI-NET.04, .06 and .09. Leave `config_file_profile` empty.
5. **Plan**, read it, then **Apply**. **Destroy** is on the same stack page.

Resource Manager is the easier route for the security portfolio: it holds the state for you, encrypted, and the stack's job logs become part of your evidence.

## Home region

IAM objects (compartments, groups, dynamic groups, policies, tag namespaces, network sources, ZPR configuration, security attributes and ZPR policies) can only be written in the tenancy's **home region**. The projects that create them carry a second provider, `oci.home`, pointed at `var.home_region`. Everything else is built in `var.region`. If your home region is where you're building, set both to the same value.

## Order

Projects are numbered in build order. Each README's **Needs** line says which earlier ones must exist. When a later project changes an earlier one, it does so through a documented variable on the earlier project plus a re-apply, for example OCI-SEC.04 → OCI-SEC.01 `audit_bucket_kms_key_id`. The full list is in the root README.

## Protect the state

Some state files hold secrets:

- IPSec shared secrets (OCI-NET.02).
- Generated ADB admin passwords (OCI-SEC.09, and OCI-NET.08 when its ADB is on).
- The TLS private key for the self-signed certificate (OCI-NET.05).

So:

- Never commit state or `terraform.tfvars`. The repo's `.gitignore` blocks `*.tfstate*`, `*.tfvars` and `tfplan`.
- With the CLI, keep the state on an encrypted disk, or move it to a remote backend once the lab outlives a single sitting.
- With Resource Manager, the state stays in the service. Limit `manage orm-stacks` to the people who would be allowed to read those secrets.

## Offline checks

`./scripts/validate-all.sh` runs `terraform fmt -check` and `terraform validate` on all 20 projects with no OCI credentials. The GitHub workflow in `.github/workflows/terraform-checks.yml` does the same on every push, on Terraform 1.5.7.

## Tear down

Follow [scripts/teardown-order.md](../scripts/teardown-order.md). The order matters, because later projects depend on earlier ones and a few switches have to be undone first.
