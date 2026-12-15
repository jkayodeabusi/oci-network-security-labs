# OCI-NET.09 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 9.1 Transit flow logs [step 61]

**Fixed (N22):** the source enables flow logs "on the DRG", which isn't an enablement point. Log the subnet every transit flow crosses.

**Logging → Logs → Enable service log**:

- Service **Flow logs**, enablement point **Subnet**, resource `oci-net-hub-fw-subnet`.
- Category **All records**. Log name `oci-net-hub-fw-subnet-flow`, log group `oci-net-flow-logs`.

## 9.2 Topology [step 62]

**Network Command Center → Network visualizer**. Pick the region, and tick **Show DRG attachments** and **Remote connections**. Screenshot it for the portfolio.

## 9.3 Alarms [replaces steps 63–65]

1. **Developer services → Notifications → Create topic** `oci-net-alerts`. Then **Create subscription**: Email, your address. Confirm it from the email.
2. **Observability & Management → Monitoring → Alarm definitions → Create alarm**, four times. Use **Advanced mode** and paste the query:

   | Name | Namespace | Query (MQL) | Severity |
   |---|---|---|---|
   | `oci-net-vpn-tunnel-down` | oci_vpn | `TunnelState[1m].max() == 0` | Critical |
   | `oci-net-lb-unhealthy-backends` | oci_lbaas | `UnHealthyBackendServers[1m].max() > 0` | Critical |
   | `oci-net-lb-5xx` | oci_lbaas | `HttpResponses5xx[5m].sum() > 10` | Warning |
   | `oci-net-nlb-unhealthy-backends` | oci_nlb | `UnHealthyBackendServers[1m].max() > 0` | Critical |

   Trigger delay 5 minutes. Destination: topic `oci-net-alerts`.

**Fixed (N23):** the source looks for tunnel flaps in audit logs. Audit only records API calls. Tunnel state is a metric.

**Fixed (N16):** the source's "data exfiltration" and "cross-spoke" queries use `bin()`. If you want them, write them in the style of [OCI-NET.06 queries](../OCI-NET.06-troubleshooting-flow-logs/queries/), for example:

```
'Log Source' = 'OCI VCN Flow Unified Schema Logs' and Action = accept and not 'Destination IP' like '10.%'
| stats sum('Bytes Out') as BytesOut by 'Source IP'
| where BytesOut > 1000000000
```

(The field name `Bytes Out` is an assumption. Check it in the Fields panel.)

## 9.4 Scheduled path checks

**Fixed (N24):** Path Analyzer has no schedule option. Keep the tests from OCI-NET.03, .04 and .06 saved, and run [scripts/run-path-tests.sh](scripts/run-path-tests.sh) daily from cron, OCI DevOps or GitHub Actions with an OCI API key.
