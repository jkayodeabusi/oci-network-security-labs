# Hunting queries for OCI-SEC.10

These are the source's five queries rewritten in valid Logging Analytics syntax:

- `bin()`, `EXTRACT_HOUR()` and SQL-style `| where … in (…)` pipelines aren't Logging Analytics commands.
- Grouping uses `stats … by`, time buckets use `timestats span=…`, and hours come from `eval … formatDate()`.

None of them was run against a live tenancy. Field names (`User Name`, `Client Host IP`, `Event Name`, `Status`) follow the *OCI Audit Logs* source. Check them in the **Fields** panel before you save the searches.

If Logging Analytics isn't on, `../scripts/collect-evidence.sh` answers the same questions with `oci logging-search search-logs`, which needs no onboarding.
