# Vault crypto operations outside 07:00-20:00 UTC.
# UNVERIFIED (review S24): whether Vault data-plane calls (Decrypt, Encrypt, GenerateDataEncryptionKey)
# appear in your audit log at all. Before relying on this, run the query unfiltered by hour for a
# day in which you know the key was used, and confirm rows come back.
'Log Source' = 'OCI Audit Logs' and 'Event Name' in (Decrypt, Encrypt, GenerateDataEncryptionKey, Sign)
| eval Hour = formatDate(Time, 'HH')
| where Hour < 07 or Hour > 20
| stats count as KeyOps by 'User Name', 'Client Host IP', Hour
| sort -KeyOps
