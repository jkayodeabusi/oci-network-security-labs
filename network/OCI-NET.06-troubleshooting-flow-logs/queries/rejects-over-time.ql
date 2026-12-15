# Rejects per source in 5-minute buckets, for a chart (timestats is the time-bucketing command).
'Log Source' = 'OCI VCN Flow Unified Schema Logs' and Action = reject
| timestats span = 5minute count by 'Source IP'
