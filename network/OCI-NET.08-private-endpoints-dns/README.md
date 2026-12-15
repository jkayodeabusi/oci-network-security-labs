# OCI-NET.08 · Private endpoints and hybrid DNS

AgbabuLLC's auditors want Object Storage and the database reachable only from inside the VCN, never over the internet. Its on-prem names (`corp.example.local`) must also resolve from OCI.

## What you build

```
 oci-net-prod-vcn
   app subnet 10.0.1.0/24
     oci-net-objstore-pe  → ocinetpe-<namespace>.private.objectstorage.<region>.oci.customer-oci.com
     resolver endpoint oci_net_forwarder 10.0.1.53 (forwarding) ── corp.example.local → 192.168.1.53 (on-prem DNS)
   db subnet 10.0.2.0/24
     oci-net-adb (private endpoint only, NSG db)        ← enable_private_adb (⚠️ paid)
     adb.internal.example.com → private IP
   NSG oci-net-prod-nsg-endpoints: 443 + DNS 53 from 10.0.0.0/16
```

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.08-private-endpoints-dns/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: An Object Storage private endpoint, not only the service gateway](architecture/adr-001-private-endpoint-vs-sgw.md) and [threat notes](architecture/threat-notes.md)

## Needs

- OCI-NET.01 and OCI-NET.05 (the private view and the `internal.example.com` zone).
- OCI-NET.02 with a real peer, if you want on-prem DNS answers.

## Cost

| Item | Price | Default |
|---|---|---|
| Object Storage private endpoint | check the [price list](https://www.oracle.com/cloud/price-list/) | on |
| DNS resolver endpoint | per endpoint-hour (small) | on |
| Paid ADB | 2 ECPU minimum, per ECPU-hour + storage | **off** |

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
terraform output oci_net_05_forwarding_rules
```

Paste that output into OCI-NET.05's `terraform.tfvars` and re-apply OCI-NET.05. The VCN resolver is managed there, so the forwarding rule is too.

## Prove it

From an instance in the prod VCN (for example `oci-net-zpr-app`):

```bash
dig +short ocinetpe-<namespace>.private.objectstorage.<region>.oci.customer-oci.com   # 10.0.1.x
oci os object list -bn <bucket> --endpoint https://ocinetpe-<namespace>.private.objectstorage.<region>.oci.customer-oci.com
dig +short objectstorage.<region>.oraclecloud.com     # still the PUBLIC address: untouched
dig +short adb.internal.example.com                   # private ADB IP (if enabled)
dig +short dc1.corp.example.local                     # answered by on-prem DNS (needs a live VPN)
```

## Clean up

1. Remove `forwarding_rules` from OCI-NET.05 and re-apply it.
2. `terraform destroy` here. A paid ADB ends its billing when it's terminated.

## Fixes from the source document

- **N19:** the source overrode `objectstorage.<region>.oraclecloud.com` in a private zone, which drags **every** bucket call into the endpoint, and the endpoint only serves its access targets. The endpoint's own FQDN is used instead.
- **N20:** the source made the Always Free `oci-sec-adb` private. Always Free ADB can't have a private endpoint, so this project builds its own paid ADB behind a switch.
- **N21:** a forwarding rule needs a **forwarding resolver endpoint** first, so it's created here at 10.0.1.53.
- The ADB admin password is generated (`random_password`) and sits in the Terraform state. OCI-SEC.04 shows the Vault-generated alternative.
