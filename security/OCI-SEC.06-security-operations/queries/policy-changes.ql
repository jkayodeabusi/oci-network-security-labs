# Every IAM policy change with who made it (last 7 days).
'Log Source' = 'OCI Audit Logs' and 'Event Name' in (CreatePolicy, UpdatePolicy, DeletePolicy)
| fields 'Event Name', 'User Name', 'Client Host IP', 'Compartment Name', Time
| sort -Time
