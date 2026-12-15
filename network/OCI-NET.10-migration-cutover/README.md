# OCI-NET.10 · Data-centre migration and DNS cutover

AgbabuLLC moves its customer portal from the data centre to OCI. The move has a temporary sync tunnel, a parallel run, a DNS switch with a one-apply rollback, and go/no-go gates that a script can check.

## What you build

- An optional **temporary** IPSec connection `oci-net-migration-vpn`, static routes, on its own CPE. Every temporary resource is tagged `Temporary=true` and `RemoveAfter=<date>`.
- Three **gate alarms** on the prod load balancer:
  - `oci-net-gate-lb-backends-healthy`
  - `oci-net-gate-lb-5xx-rate`
  - `oci-net-gate-lb-p95-latency`

  Plus a fourth on the migration tunnel when it exists.
- [scripts/cutover-check.sh](scripts/cutover-check.sh): prints every gate's state and exits 0 for GO, 1 for NO-GO.
- The DNS steps use OCI-NET.05's `www_ttl` and `www_override_ip` variables, so every DNS change is one `terraform apply`.

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.10-migration-cutover/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: A one-variable DNS switch, gated by alarms](architecture/adr-001-dns-switch-with-gates.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-NET.05 (the LB and the `www` record) and OCI-NET.09 (the `oci-net-alerts` topic).

## Cost

Alarms are free at this volume, and the VPN has no hourly charge. Remove the migration VPN by its `RemoveAfter` date anyway, because forgotten tunnels are an attack surface.

## The runbook

| When | Action | Command |
|---|---|---|
| T-7 days | Lower TTL so resolvers forget the old answer quickly | OCI-NET.05: `www_ttl = 60` → apply |
| T-7 → T-1 | Parallel run: on-prem users test OCI through the migration tunnel | OCI-NET.10: `enable_migration_vpn = true` |
| T-1 | Point www at on-prem explicitly (so the T-0 change is a single value) | OCI-NET.05: `www_override_ip = "<on-prem IP>"` |
| T-0 | **GO/NO-GO** | `./scripts/cutover-check.sh <compartment_ocid>` must print GO |
| T-0 | Cut over | OCI-NET.05: `www_override_ip = ""` → apply |
| T+0 → T+1h | Watch the gates | `./scripts/cutover-check.sh <compartment_ocid>` every 10 min |
| any gate FIRING | **Roll back** | OCI-NET.05: `www_override_ip = "<on-prem IP>"` → apply (resolvers follow within 60 s) |
| T+7 days | Restore TTL, remove the temporary tunnel | OCI-NET.05 `www_ttl = 300`; OCI-NET.10 `enable_migration_vpn = false` |

The gates are about OCI's side only. Also agree a business check, such as "test order placed", and add it to the go/no-go list.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
```

## Prove it

1. `./scripts/cutover-check.sh <compartment_ocid>` prints GO while the backends are healthy.
2. Stop the app endpoint. The `oci-net-gate-lb-backends-healthy` gate fires, and the script prints NO-GO and exits 1.
3. Do a full rehearsal with a domain you own: lower the TTL, switch, check `dig`, roll back, check `dig` again.

## Post-migration audit [source step 74]

- Path Analyzer: run every saved test (OCI-NET.09 script). All should match their expected verdict.
- Search for leftovers: **Search → Advanced resource query** → `query all resources where (freeformTags.key = 'Temporary')`. It should return nothing after T+7.

## Clean up

`terraform destroy`, and restore OCI-NET.05 `www_ttl` and `www_override_ip`.

## Fixes from the source document

- **N25:** the migration VPN has its own CPE variable, because OCI may refuse a second IPSec connection on the same CPE + DRG pair.
- The source's validation gates (step 70) were charts to eyeball. Here they're alarms that a script can check, and the rollback is one variable instead of a manual record edit.
