# Failed console sign-ins by user and source IP (last 24 h). Identity-domain sign-ins are logged
# by the domain; field names depend on the log source, so check them in the Fields panel.
'Log Source' = 'OCI Audit Logs' and 'Event Name' like '%Login%' and Status != 200
| stats count as Failures by 'User Name', 'Client Host IP'
| where Failures > 5
| sort -Failures
