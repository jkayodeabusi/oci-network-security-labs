# Port Scan Detection: one source hitting 10+ ports with 50+ rejects.
# Set the time picker to the last 5 minutes (or run it as a 5-minute scheduled detection rule).
# Fixed (review N16): bin() and count_distinct() aren't Logging Analytics commands.
'Log Source' = 'OCI VCN Flow Unified Schema Logs' and Action = reject
| stats count as Rejects, distinctcount('Destination Port') as Ports by 'Source IP'
| where Rejects > 50 and Ports > 10
| sort -Rejects
