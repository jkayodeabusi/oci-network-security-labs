# OCI-NET.06 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 6.1 Flow logs [step 41]

1. **Observability & Management → Logging → Log groups → Create log group**: `oci-net-flow-logs`.
2. **Logs → Enable service log**, three times:
   - Service **Networking: Flow logs**, enablement point **Subnet**.
   - Resource: `oci-net-prod-web`, then `oci-net-prod-app`, then `oci-net-prod-db`.
   - Log category **All records**, so you get accepted and rejected traffic.
   - Log names `oci-net-prod-web-flow`, `oci-net-prod-app-flow`, `oci-net-prod-db-flow`. Log group `oci-net-flow-logs`, retention 30 days.

**Fixed (N15):** the 2024 flow logs also offer a **VCN** enablement point (every subnet at once) and **capture filters** (sample or filter what's logged). Subnet-level is used here so each log maps to one tier.

## 6.2 Path Analyzer tests [step 42]

**Network Command Center → Path Analyzer → Create analysis**. Use **Save** to keep each one:

| Name | Source IP | Destination IP | TCP port | Expected |
|---|---|---|---|---|
| 1 web-to-app-8080 | 10.0.0.10 | 10.0.1.10 | 8080 | Reachable |
| 2 app-to-db-1521 | 10.0.1.10 | 10.0.2.10 | 1521 | Reachable |
| 3 web-to-db-1521 | 10.0.0.10 | 10.0.2.10 | 1521 | Not reachable (db NSG) |
| 4 app-to-internet-443 | 10.0.1.10 | 8.8.8.8 | 443 | Reachable via NAT |
| 5 db-to-internet-443 | 10.0.2.10 | 8.8.8.8 | 443 | Not reachable (isolated-rt has no default route) |

## 6.3 The drills [steps 43–47]

Use the table in the README. For each drill:

1. Make the break.
2. Run the matching test, and write down the verdict and the hop where it stops.
3. Open the log for the destination subnet: **Logging → Search**, log `oci-net-prod-<tier>-flow`, query `data.action = 'REJECT'`, last 15 minutes.
4. Fix it and run the test again.

## 6.4 Logging Analytics (optional) [steps 48–49]

1. **Observability & Management → Logging Analytics → Start using Logging Analytics**. This onboards the tenancy; check pricing first.
2. **Administration → Log groups → Create**: `oci-net-flow-la`.
3. **Service connector hub → Create connector** `oci-net-flow-to-la`:
   - Source **Logging**, log group `oci-net-flow-logs`.
   - Target **Logging Analytics**, log group `oci-net-flow-la`.
   - Accept the policy the wizard offers.
4. **Log explorer**: paste [queries/port-scan.ql](queries/port-scan.ql), set the time range to 5 minutes, then **Save as**. Repeat with [queries/lateral-movement.ql](queries/lateral-movement.ql) (10 minutes).

**Fixed (N16):** the source's `bin('Time', 5m)` and `count_distinct()` don't exist in Logging Analytics. The rewritten queries use `stats … by`, `distinctcount()` and `timestats span=…`.
