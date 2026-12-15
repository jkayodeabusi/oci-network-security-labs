# Principals with more than 10 successful delete/terminate calls in the window (set 10 minutes,
# or run as a 10-minute scheduled detection rule).
'Log Source' = 'OCI Audit Logs' and Status = 200 and ('Event Name' like 'Delete%' or 'Event Name' like 'Terminate%')
| stats count as Deletions by 'User Name'
| where Deletions > 10
| sort -Deletions
