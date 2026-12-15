# OCI-SEC.08 · Zero Trust Packet Routing across hub and spoke

NSGs and security lists follow IP addresses. AgbabuLLC wants rules that follow the **workload**:

- web may call app on 8080
- app may call db on 1521–1522
- nothing else, even across VCNs and even if someone opens an NSG by mistake.

## What you build

```
 namespace oci-sec-tiers (root)
   tier: web | app | db         vcn: hub | spoke

 oci-sec-web-tier   in vcn:hub VCN    allow '10.0.0.0/24' → tier:web  tcp/8080   (the LB in the DMZ)
 oci-sec-web-to-app allow tier:web in vcn:hub VCN → tier:app tcp/8080 in vcn:spoke VCN   (cross-VCN)
 oci-sec-app-to-db  in vcn:spoke VCN  allow tier:app → tier:db  tcp/1521-1522
 oci-sec-bastion-ssh in vcn:spoke VCN allow '10.1.0.0/24' → tier:app, tier:db  tcp/22
 (no web → db statement: with ZPR enforcing, anything not allowed is dropped)
```

Then OCI-SEC.02, re-applied with `zpr_attributes = true`, labels:

- the VCNs `oci-sec-tiers.vcn:hub` and `:spoke`
- the endpoints `oci-sec-tiers.tier:web`, `:app` and `:db`, all in **enforce** mode.

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.08-zero-trust-packet-routing/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Allow-only ZPR policies, no explicit deny](architecture/adr-001-allow-only-no-deny.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-SEC.02, with its test endpoints. Home region. If OCI-NET.04 already enabled ZPR, set `enable_zpr_configuration = false`.

## Cost

$0.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
# then
cd ../../OCI-SEC.02-hub-spoke-network-security/terraform
terraform apply -var zpr_attributes=true     # or set it in terraform.tfvars
```

## Prove it

Path Analyzer, saved tests:

| Test | Expected |
|---|---|
| `oci-sec web-to-app-8080` | Reachable |
| `oci-sec app-to-db-1521` | Reachable |
| `oci-sec web-to-db-1521` | Not reachable (NSG today) |
| `oci-sec web-to-app-22` | Not reachable |

**Break it:** set `break_open_db_nsg = true` and apply. The db NSG now admits the DMZ on 1521, but `web-to-db-1521` stays **not reachable**, and the analysis now names **ZPR** as the blocker. Set it back to false.

From the web endpoint (console connection): `curl -m 5 http://10.1.0.10:8080/health` works. `nc -zv -w 5 10.1.1.10 1521` times out.

## Clean up

1. Re-apply OCI-SEC.02 with `zpr_attributes = false`.
2. `terraform destroy` here. If you're keeping ZPR for OCI-NET.04, set `enable_zpr_configuration = false` and apply before destroying.

## Fixes from the source document

- **X4:** the policies are rewritten in Oracle's ZPR grammar. Same-VCN rules use `in <vcn attr> VCN allow …`. The web → app rule uses the cross-VCN form (Feb 2026).
- **X5:** attributes go on the **VCN** and the **endpoints**, not subnets. Subnets can't carry security attributes.
- **S20:** the DMZ route to the spoke exists (OCI-SEC.02), so a denied test is denied by ZPR, not by missing routes.

## Not verified live

Cross-VCN ZPR traffic here passes through a forwarding VM (`oci-sec-hub-router`), which carries no ZPR attribute. Oracle's cross-VCN examples go VCN → DRG → VCN. Whether ZPR evaluates a flow the same way when a forwarding instance sits in the middle wasn't confirmed. The Path Analyzer verdict on `web-to-app-8080` is the test: if it's blocked, the router hop is the reason.
