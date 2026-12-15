# OCI-NET.10 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 10.1 Temporary migration VPN [step 66]

1. **CPE → Create**: `oci-net-migration-cpe`, with the public IP of the on-prem migration device.
   **Fixed (N25):** this is a separate CPE. OCI may refuse a second IPSec connection on the same CPE + DRG pair.
2. Add tags: **Free-form tags** `Temporary = true`, `RemoveAfter = 2027-01-31`, `Purpose = migration`.
3. **Site-to-Site VPN → Create IPSec connection** `oci-net-migration-vpn`:
   - CPE `oci-net-migration-cpe`, DRG `oci-net-shared-drg`.
   - Static route `192.168.50.0/24`. Both tunnels **Static routing**.
   - Same tags.

## 10.2 Parallel run [step 67]

From an on-prem host, over the migration tunnel:

```bash
curl -k https://10.0.0.x/health     # the LB's private IP, or the public IP from the internet
```

The app tier answers. Fix anything that differs from on-prem before you go further.

## 10.3 Lower the TTL [step 68]

If OCI-NET.05 uses a steering policy, edit the policy and set **TTL** to `60`. With a plain A record, edit the `www` record's TTL instead.

Wait at least the **old** TTL (300 s) plus a margin. In practice, do this 7 days ahead, as the source says, so nothing anywhere still caches the old value.

## 10.4 Gates [step 70]

**Monitoring → Alarm definitions → Create**. All of them are Critical, with a trigger delay of 1 minute, sent to topic `oci-net-alerts`:

| Name | Namespace | Query |
|---|---|---|
| `oci-net-gate-lb-backends-healthy` | oci_lbaas | `UnHealthyBackendServers[1m]{resourceId = "<LB OCID>"}.max() > 0` |
| `oci-net-gate-lb-5xx-rate` | oci_lbaas | `HttpResponses5xx[5m]{resourceId = "<LB OCID>"}.sum() > 5` |
| `oci-net-gate-lb-p95-latency` | oci_lbaas | `BackendTimeFirstByte[5m]{resourceId = "<LB OCID>"}.percentile(0.95) > 800` |
| `oci-net-gate-migration-tunnel` | oci_vpn | `TunnelState[1m]{parentResourceId = "<IPSec OCID>"}.max() == 0` |

**Fixed:** the source's gates were things to look at on a chart. As alarms, `scripts/cutover-check.sh` can read them and give a yes/no answer.

## 10.5 Cutover [step 69]

1. Run `./scripts/cutover-check.sh <compartment_ocid>`. Go on only if it prints **GO**.
2. Point `www` at the OCI load balancer: edit the steering policy's primary answer, or the A record.
3. Re-run the check every 10 minutes for the first hour.

## 10.6 Rollback [step 71]

If any gate fires: set `www` back to the on-prem IP. With TTL 60, resolvers follow within a minute.

## 10.7 Tidy up [steps 72–74]

1. After 7 stable days, delete `oci-net-migration-vpn`, then `oci-net-migration-cpe`.
2. Set the TTL back to `300`.
3. Run the post-migration audit in the README.
