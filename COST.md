# Cost

Most of these labs fit inside OCI's Always Free resources and the free allowances of the services they use. Every paid or hard-to-undo feature sits behind a variable that defaults to **off**.

Rates change, and Oracle's [price list](https://www.oracle.com/cloud/price-list/) refused automated reads during the build. So this page gives the **billing unit** for each item and only quotes a figure where one was confirmed. Before turning anything on, check the rate in the [cost estimator](https://www.oracle.com/cloud/costestimator.html) for your region and currency.

## Paid switches (all default off)

| Variable | Project | What it bills | Rate |
|---|---|---|---|
| `enable_network_firewall` | OCI-NET.04 | per firewall-hour, plus data processing after 10 TB/month | **$2.75/hour**, about $66/day (Oracle estimator, Dec 2026) |
| `enable_vtap` | OCI-NET.04 | the collector instance (the VTAP itself is free) | instance shape rate, or Always Free A1 if it fits |
| `enable_fastconnect` | OCI-NET.02 | port-hour, plus the partner's charges | estimator |
| `enable_private_adb` | OCI-NET.08 | ECPU-hour (2 ECPU minimum) + storage | estimator |
| `adb_mode = "paid_private"` | OCI-SEC.09 | ECPU-hour (2 ECPU minimum) + storage | estimator |
| `enable_logging_analytics` | OCI-NET.06, .09, OCI-SEC.06 | storage units after the free tier | estimator |
| `vault_type = "VIRTUAL_PRIVATE"` | OCI-SEC.04 | per vault-hour, **until deletion finishes 7–30 days later** | estimator |
| `instance_shape = "VM.Standard.E5.Flex"` | OCI-NET.03, .04, OCI-SEC.02 | OCPU-hour + memory GB-hour | estimator |

## Always Free limits to watch

- **Ampere A1: 4 OCPU and 24 GB per tenancy, in total.**
  - The network portfolio uses up to 5 A1 instances: the OCI-NET.03 router, three OCI-NET.04 tier endpoints and the optional VTAP collector.
  - The security portfolio uses 4: the OCI-SEC.02 router and three endpoints.

  At 1 OCPU each, either portfolio fills the allowance on its own. Run one portfolio at a time, or set `instance_shape` to a paid shape for the second.
- **One 10 Mbps flexible load balancer per tenancy.** OCI-NET.05 and OCI-SEC.02 each create one. The second is billed. OCI-NET.05's LB can burst to 100 Mbps, and bandwidth above 10 Mbps is billed when used.
- **Logging: 10 GB of ingestion a month.** Flow logs in a quiet lab stay far below this.
- **Two Always Free Autonomous Databases.** OCI-SEC.09's default mode uses one.

## Free at any lab volume

VCNs, subnets, gateways, DRGs and RPCs (data transfer aside), NSGs, Path Analyzer, Network Load Balancer, ZPR, Bastion, Cloud Guard, security zones, Vulnerability Scanning, IAM, identity domain (Free type) MFA and sign-on policies, tags, Events, Connector Hub, and Monitoring alarms with ONS email within the monthly allowances.

## Small charges

These are cents to a few dollars a month in a lab:

- NAT gateway data processing (per GB).
- Outbound data transfer (per GB, after the first 10 TB/month free).
- Cross-region RPC traffic (per GB).
- DNS: zones, queries, health checks and steering (OCI-NET.05).
- The Object Storage private endpoint and the DNS resolver endpoint (OCI-NET.08).
- WAF: per policy and per million requests, after the free allowance (OCI-SEC.02).
- Vault key versions beyond the free allowance (OCI-SEC.04).
- Object Storage for audit logs.

## Charges that outlive `terraform destroy`

- **Vault keys and vaults** wait 7–30 days in *Pending deletion*. A DEFAULT vault costs nothing while it waits. A VIRTUAL_PRIVATE vault keeps billing.
- **Buckets with retention rules** (OCI-SEC.01, OCI-SEC.10) can't be emptied until you remove the rule (possible only while it's unlocked) or the objects age out.
- Anything outside these projects' Terraform state. Use the leftover query in [scripts/teardown-order.md](scripts/teardown-order.md).
