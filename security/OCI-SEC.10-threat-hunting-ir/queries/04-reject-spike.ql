# Rejected flows per source in 5-minute buckets (chart). Single source + many ports = port scan.
'Log Source' = 'OCI VCN Flow Unified Schema Logs' and Action = reject
| timestats span = 5minute count as Rejects by 'Source IP'
