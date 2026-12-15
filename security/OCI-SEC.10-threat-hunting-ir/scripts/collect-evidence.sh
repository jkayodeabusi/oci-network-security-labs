#!/usr/bin/env bash
# Pull every audit event by one principal in a time window into a JSON file for the evidence bucket.
# Works without Logging Analytics (uses the Logging Search API).
# Usage: ./collect-evidence.sh <compartment_ocid> <principal_name> <start RFC3339> <end RFC3339> [profile]
# Example: ./collect-evidence.sh ocid1.tenancy... john.smith 2026-12-15T02:00:00Z 2026-12-15T03:00:00Z
# Not run against a live tenancy. Needs the OCI CLI and jq.
set -euo pipefail
COMP="${1:?compartment or tenancy OCID}"; WHO="${2:?principal name}"
START="${3:?start}"; END="${4:?end}"; PROFILE="${5:-DEFAULT}"
OUT="evidence-${WHO}-$(date -u +%Y%m%dT%H%M%SZ).json"

QUERY="search \"${COMP}/_Audit_Include_Subcompartment\" | where data.identity.principalName = '${WHO}' | sort by datetime asc"
oci logging-search search-logs --profile "$PROFILE" \
  --search-query "$QUERY" --time-start "$START" --time-end "$END" --limit 1000 --output json > "$OUT"

echo "Saved $(jq '.data.results | length' "$OUT") events to $OUT"
jq -r '.data.results[].data.logContent.data | [.eventTime // "", .eventName // "", .resourceName // "", .request.action // "", (.response.status|tostring)] | @tsv' "$OUT" | head -50 | column -t -s $'\t'
sha256sum "$OUT" | tee "$OUT.sha256"
echo
echo "Upload both files to the evidence bucket:"
echo "  oci os object put -bn oci-sec-incident-<id> --file $OUT && oci os object put -bn oci-sec-incident-<id> --file $OUT.sha256"
