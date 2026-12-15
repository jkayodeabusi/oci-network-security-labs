# OCI-NET.04 · Network Firewall, Zero Trust Packet Routing and VTAP

Three layers of control on the same traffic:

1. A stateful **Network Firewall** with IDS/IPS at the hub's inspection point, for spoke-to-spoke and spoke-to-internet flows.
2. **ZPR**: intent-based rules that follow workload labels (web → app → db), whatever the IP.
3. **VTAP**: mirror an instance's packets to a collector for deep analysis.

## What you build

```
 hub fw subnet 10.100.0.0/24
   oci-net-network-firewall 10.100.0.20  ← enable_network_firewall (⚠️ paid)
     policy oci-net-fw-policy:
       1 inspect-spoke-to-spoke-apps  INSPECT + IDS   spokes → spokes, app-8080 / db-oracle
       2 allow-oracle-updates         ALLOW            spokes → *.oracle.com, *.oraclecloud.com
       3 default-deny                 DROP             everything else (LAST)
     logs: trafficlog, threatlog → log group oci-net-fw-logs

 prod VCN (label oci-net-tiers.vcn:prod)
   oci-net-zpr-web 10.0.0.10  tier:web ─8080→ oci-net-zpr-app 10.0.1.10  tier:app ─1521→ oci-net-zpr-db 10.0.2.10  tier:db
                  └──────────────────────── deny ─────────────────────────────────────────┘
   VTAP oci-net-app-vtap: app VNIC → oci-net-vtap-collector 10.0.1.20 (UDP 4789)   ← enable_vtap
```

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.04-firewall-zpr-vtap/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: ZPR as a second layer on top of NSGs, not a replacement](architecture/adr-001-zpr-with-nsgs.md) and [threat notes](architecture/threat-notes.md)

## Needs

- OCI-NET.01 and OCI-NET.03.
- The **home region** for ZPR objects (namespace, attributes, policies).
- **A1 budget:** the three tier endpoints use 3 OCPU, and OCI-NET.03's router uses 1. Set OCI-NET.03 `enable_test_instances = false` before this. With VTAP on, the collector is a fifth OCPU, so destroy the router first (firewall mode) or use `instance_shape = "VM.Standard.E5.Flex"`.

## Cost

| Item | Price | Default |
|---|---|---|
| Network Firewall | **$2.75 per firewall-hour** (Oracle cost estimator, Dec 2026), plus data processing beyond 10 TB/month | **off** |
| ZPR, security attributes | no charge | on |
| VTAP | no charge for the VTAP; the collector VM is a normal instance | off |
| 3 tier endpoints | Always Free A1 | on |

Set `enable_network_firewall = true` only for the session in which you test it. A day costs about $66.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # set home_region
terraform init && terraform apply
```

Then, in this order:

1. Re-apply **OCI-NET.01** with `zpr_vcn_value = "prod"`. Until the VCN carries the label, the `in oci-net-tiers.vcn:prod VCN` statements match nothing.
2. If the firewall is on: re-apply **OCI-NET.03** with `next_hop_ip = "10.100.0.20"` and `deploy_router_vm = false`.

## Prove it

| Test | Where | Expected |
|---|---|---|
| `zpr web-to-app-8080` | Path Analyzer (saved) | Reachable |
| `zpr app-to-db-1521` | Path Analyzer | Reachable |
| `zpr web-to-db-1521` | Path Analyzer | **Not reachable** (NSG today; ZPR after the break-it) |
| Firewall in path | OCI-NET.03's `spoke-a to spoke-b` analysis | hops show `oci-net-network-firewall` |
| IDS | console connection on `oci-net-spoke-a-test`: `curl "http://10.21.0.10:8080/?q=../../etc/passwd"` | threat log entry in `oci-net-fw-threatlog` |

## Break it

Set `break_open_db_nsg = true` and apply. The NSG now allows web → db on 1521, but ZPR has no such allow (and an explicit deny), so `web-to-db-1521` stays **unreachable**. The analysis names the ZPR policy as the blocker. Set it back to `false`.

## Clean up

1. If the firewall was on, re-apply OCI-NET.03 with `next_hop_ip = "10.100.0.10"` and `deploy_router_vm = true` **first**. Otherwise the spokes lose their next hop when the firewall goes.
2. Re-apply OCI-NET.01 with `zpr_vcn_value = ""`.
3. `terraform destroy` here. Destroying `oci_zpr_configuration` turns ZPR off for the tenancy. If other work uses ZPR, set `enable_zpr_configuration = false` and apply before destroying.

## Fixes from the source document

- **N4:** ports live in services and service lists, not application lists.
- **N5:** the source had an INSPECT rule with no conditions above the deny, so the deny never fired. Here inspection rides on the allow rule, and the deny is last.
- **N6:** the app tier is 8080, not 443.
- **N7:** the source never routes traffic to the firewall. OCI-NET.03's `next_hop_ip` does.
- **N8:** the price is $2.75/h, not ≈$1.50/h, and the firewall is gated.
- **X4:** ZPR statements are rewritten in Oracle's grammar.
- **X5:** attributes go on the VCN and the endpoints (instances), never on subnets.
- **N9:** the deny is kept to record intent. The source's claim that it's needed for audit was removed.
