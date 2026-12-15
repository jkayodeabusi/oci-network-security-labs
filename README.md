# OCI Network and Security Labs

There are two Oracle Cloud Infrastructure portfolios of ten projects each: **network** and **security**. Both are set at the fictional company *AgbabuLLC*. Every project ships three things:

- **Terraform** that builds the end state.
- A **console click-through guide** that reaches the same state by hand.
- A **README** with the case, the build, a *Prove it* checklist and the clean-up.
- An **architecture report** in `architecture/`: an interactive page with the drawing (Oracle's official icons), paths, build phases and a step-by-step journey, plus the same content in Markdown with a Mermaid diagram, a STRIDE threat-notes table and one ADR for the project's key design decision. All 20 are listed at [https://jkayodeabusi.github.io/oci-network-security-labs/](https://jkayodeabusi.github.io/oci-network-security-labs/).

The projects started as two console-only portfolio documents. Before anything was built, every step was checked against Oracle's documentation and the OCI Terraform provider's schema. Steps that would fail, give the wrong result without an error, or cost a lot or be impossible to undo were fixed. Each fix is marked **Fixed:** in the guides. The full list, with reasons, is in [docs/source-review.md](docs/source-review.md).

> ⚠️ **Some of these labs can create billable resources.** Everything paid sits behind a switch that defaults to off, and most projects run on Always Free resources. Read [COST.md](COST.md), set a budget alert, and tear down in the order given in [scripts/teardown-order.md](scripts/teardown-order.md).

> **Status:** written and checked offline (`terraform validate` on all 20 projects, provider 9.16.0). **Nothing has been deployed to an OCI tenancy yet**, and each README lists what it couldn't confirm without a live run.

## Network portfolio (`oci-net-*`)

| ID | Project | Needs | Report |
|---|---|---|---|
| OCI-NET.01 | [VCN foundation and segmentation](network/OCI-NET.01-vcn-foundation/) | none | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.01-vcn-foundation/architecture/solution-report.html) |
| OCI-NET.02 | [Hybrid connectivity: Site-to-Site VPN and FastConnect](network/OCI-NET.02-hybrid-vpn-fastconnect/) | .01 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.02-hybrid-vpn-fastconnect/architecture/solution-report.html) |
| OCI-NET.03 | [Hub-and-spoke with transit routing](network/OCI-NET.03-hub-spoke-transit/) | .01 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.03-hub-spoke-transit/architecture/solution-report.html) |
| OCI-NET.04 | [Network Firewall, Zero Trust Packet Routing and VTAP](network/OCI-NET.04-firewall-zpr-vtap/) | .01, .03 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.04-firewall-zpr-vtap/architecture/solution-report.html) |
| OCI-NET.05 | [Application delivery and DNS](network/OCI-NET.05-app-delivery-dns/) | .01, .04 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.05-app-delivery-dns/architecture/solution-report.html) |
| OCI-NET.06 | [Troubleshooting with flow logs and Path Analyzer](network/OCI-NET.06-troubleshooting-flow-logs/) | .01 (+ .04 endpoints) | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.06-troubleshooting-flow-logs/architecture/solution-report.html) |
| OCI-NET.07 | [Multi-region disaster recovery network](network/OCI-NET.07-multi-region-dr/) | .01, .03 (paid account) | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.07-multi-region-dr/architecture/solution-report.html) |
| OCI-NET.08 | [Private endpoints and hybrid DNS](network/OCI-NET.08-private-endpoints-dns/) | .01, .05 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.08-private-endpoints-dns/architecture/solution-report.html) |
| OCI-NET.09 | [Network observability](network/OCI-NET.09-observability/) | .03, .06 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.09-observability/architecture/solution-report.html) |
| OCI-NET.10 | [Data-centre migration and DNS cutover](network/OCI-NET.10-migration-cutover/) | .05, .09 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.10-migration-cutover/architecture/solution-report.html) |

## Security portfolio (`oci-sec-*`)

| ID | Project | Needs | Report |
|---|---|---|---|
| OCI-SEC.01 | [Secure landing zone](security/OCI-SEC.01-secure-landing-zone/) | none | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.01-secure-landing-zone/architecture/solution-report.html) |
| OCI-SEC.02 | [Hub-and-spoke network security (WAF, Bastion, NSGs)](security/OCI-SEC.02-hub-spoke-network-security/) | .01 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.02-hub-spoke-network-security/architecture/solution-report.html) |
| OCI-SEC.03 | [Federation, dynamic groups and network sources](security/OCI-SEC.03-federation-dynamic-groups/) | .01, .02 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.03-federation-dynamic-groups/architecture/solution-report.html) |
| OCI-SEC.04 | [Vault and data encryption](security/OCI-SEC.04-vault-encryption/) | .01 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.04-vault-encryption/architecture/solution-report.html) |
| OCI-SEC.05 | [Cloud Guard, security zones and vulnerability scanning](security/OCI-SEC.05-cloud-guard-posture/) | .01 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.05-cloud-guard-posture/architecture/solution-report.html) |
| OCI-SEC.06 | [Security operations: logging, alerting, SIEM feed](security/OCI-SEC.06-security-operations/) | .01, .02 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.06-security-operations/architecture/solution-report.html) |
| OCI-SEC.07 | [Identity domains and privileged access](security/OCI-SEC.07-identity-domains-pam/) | .01 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.07-identity-domains-pam/architecture/solution-report.html) |
| OCI-SEC.08 | [Zero Trust Packet Routing across hub and spoke](security/OCI-SEC.08-zero-trust-packet-routing/) | .02 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.08-zero-trust-packet-routing/architecture/solution-report.html) |
| OCI-SEC.09 | [Data classification, masking and retention](security/OCI-SEC.09-data-classification/) | .01 (+ .02, .04 for paid mode) | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.09-data-classification/architecture/solution-report.html) |
| OCI-SEC.10 | [Threat hunting and incident response](security/OCI-SEC.10-threat-hunting-ir/) | .01, .06 | [interactive](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.10-threat-hunting-ir/architecture/solution-report.html) |

The two portfolios are independent. They use separate DRGs and reuse some of the same address ranges, so **don't connect them** ([docs/address-plan.md](docs/address-plan.md)). Because both need the Always Free Ampere A1 allowance, run one at a time, or move the second onto a paid shape ([COST.md](COST.md)).

## Switches that change an earlier project

Later projects never edit an earlier project's resources directly. You set a variable on the earlier project and re-apply it.

| Set this | On | When | Why |
|---|---|---|---|
| `zpr_vcn_value = "prod"` | OCI-NET.01 | after OCI-NET.04 | labels the prod VCN for ZPR |
| `route_onprem_via_drg = true` | OCI-NET.01 | after OCI-NET.02 | prod/nonprod reach on-prem through the DRG |
| `next_hop_ip = "10.100.0.20"`, `deploy_router_vm = false` | OCI-NET.03 | after OCI-NET.04's firewall | the firewall replaces the router VM |
| `extra_hub_to_drg_cidrs = ["10.200.0.0/16"]` | OCI-NET.03 | after OCI-NET.07 | hub routes to the DR region |
| `forwarding_rules` = OCI-NET.08 output | OCI-NET.05 | after OCI-NET.08 | the VCN resolver forwards on-prem names |
| `www_ttl`, `www_override_ip` | OCI-NET.05 | during OCI-NET.10 | DNS cutover and rollback |
| `audit_bucket_kms_key_id` | OCI-SEC.01 | after OCI-SEC.04 | audit bucket encrypted with your key |
| `audit_retention_days = 365` | OCI-SEC.01 | OCI-SEC.09 | retention on the audit trail (not locked) |
| `zpr_attributes = true` | OCI-SEC.02 | after OCI-SEC.08 | VCNs and endpoints get ZPR labels |

## Every project has the same shape

```
OCI-<NET|SEC>.xx-<name>/
  README.md          the case, what you build, needs, cost, deploy, prove it, clean up, fixes
  console-guide.md   the same build by hand, with the source document's step numbers
  terraform/         a standalone root module (+ terraform.tfvars.example)
  scripts/ queries/ sql/   where the project needs them
```

## Deploy

[docs/deploy.md](docs/deploy.md) covers two routes:

- the Terraform CLI or Cloud Shell;
- OCI Resource Manager (upload the `terraform/` folder as a zip).

It also covers the home-region rule for IAM objects and protecting the state.

## Repository checks

- `scripts/validate-all.sh` runs `terraform fmt -check` and `validate` on all 20 projects, offline.
- `.github/workflows/terraform-checks.yml` runs the same on every push, on Terraform 1.5.7 (the version Resource Manager runs). It also syntax-checks the shell scripts and fails if a real-looking OCID is committed.
- State, plans, logs and `*.tfvars` are git-ignored.

## License

MIT. See [LICENSE](LICENSE).
