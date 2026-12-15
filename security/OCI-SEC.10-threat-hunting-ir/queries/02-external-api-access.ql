# API calls from public IPs outside your known ranges (last 24 h). Edit the exclusions.
'Log Source' = 'OCI Audit Logs' and Status = 200 and 'Client Host IP' != null and not 'Client Host IP' like '10.%' and not 'Client Host IP' like '192.168.%'
| stats count as Calls, earliest(Time) as FirstSeen, latest(Time) as LastSeen by 'User Name', 'Client Host IP'
| where Calls > 20
| sort -Calls
