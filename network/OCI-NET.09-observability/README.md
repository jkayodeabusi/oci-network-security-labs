# OCI-NET.09 · Network observability

AgbabuLLC's NOC wants to know about a broken tunnel or a dead backend before customers do. It also wants a scheduled way to prove that the important paths still work.

## What you build

- A flow log on the **hub inspection subnet** `oci-net-hub-fw-subnet`, added to `oci-net-flow-logs`. Every transit flow crosses this subnet, so this is where transit is visible (review N22).
- ONS topic `oci-net-alerts`, plus an optional email subscription.
- Four alarms:

  | Alarm | Metric | Fires when |
  |---|---|---|
  | `oci-net-vpn-tunnel-down` | `oci_vpn` TunnelState | a tunnel reports 0 for 5 min |
  | `oci-net-lb-unhealthy-backends` | `oci_lbaas` UnHealthyBackendServers | any backend unhealthy for 5 min |
  | `oci-net-lb-5xx` | `oci_lbaas` HttpResponses5xx | more than 10 in 5 min |
  | `oci-net-nlb-unhealthy-backends` | `oci_nlb` UnHealthyBackendServers | any backend unhealthy for 5 min |

- Optional: hub flow logs, plus firewall logs if OCI-NET.04's firewall exists, streamed to Logging Analytics.
- [scripts/run-path-tests.sh](scripts/run-path-tests.sh): re-runs every saved Path Analyzer test in a compartment. Run it from cron or a pipeline to get a daily "scheduled analysis" (review N24).

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.09-observability/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: Metric alarms for health, scripted re-runs for configuration](architecture/adr-001-metric-alarms-and-scripted-checks.md) and [threat notes](architecture/threat-notes.md)

## Needs

OCI-NET.03 (hub subnet) and OCI-NET.06 (log group). The alarms watch whatever OCI-NET.02 and OCI-NET.05 created.

## Cost

Within the free allowance for a lab: Monitoring alarms and ONS email are free up to generous monthly limits, and Logging ingestion is free to 10 GB/month. Logging Analytics is extra, and off by default.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # alert_email
terraform init && terraform apply
```

Confirm the subscription from the email OCI sends.

## Prove it

1. Without a real VPN peer, the tunnels are DOWN, so `oci-net-vpn-tunnel-down` goes to **Firing** within about 5 minutes, and the email arrives. That's the alarm working.
2. Stop `oci-net-zpr-app`. `oci-net-lb-unhealthy-backends` fires, then clears after you start it again.
3. Run `./scripts/run-path-tests.sh <compartment_ocid>`, which lists each saved test with its verdict. If the script prints `see console`, open the test in Network Command Center. The CLI reference doesn't document the result JSON, so the script searches it for any reachability field.
4. **Network Command Center → Network visualizer**: the topology of all VCNs, DRG attachments and the RPC.

## Clean up

`terraform destroy`. Unconfirmed email subscriptions expire on their own.

## Fixes from the source document

- **N22:** DRGs can't have flow logs. Transit flows are logged on the hub inspection subnet.
- **N23:** tunnel instability comes from the `TunnelState` metric, not from audit events.
- **N24:** Path Analyzer has no scheduler. The tests are saved and re-run by script.
