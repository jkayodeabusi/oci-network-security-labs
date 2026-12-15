# Sources with the most rejected flows into the spoke (last 1 h).
'Log Source' = 'OCI VCN Flow Unified Schema Logs' and Action = reject
| stats count as Rejects, distinctcount('Destination Port') as Ports by 'Source IP'
| sort -Rejects
| head 20
