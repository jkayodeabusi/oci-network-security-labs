# Lateral Movement: internal source with 20+ rejects to one internal target in the window (10 min).
'Log Source' = 'OCI VCN Flow Unified Schema Logs' and Action = reject and 'Source IP' like '10.%'
| stats count as Rejects by 'Source IP', 'Destination IP', 'Destination Port'
| where Rejects > 20
| sort -Rejects
