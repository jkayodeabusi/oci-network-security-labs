#!/usr/bin/env bash
# Writes a dated CSV of privileged-group membership for the quarterly access review.
# Usage: ./export-privileged-members.sh <domain_url> [profile]
# Read-only. Not run against a live tenancy. Needs the OCI CLI and jq.
set -euo pipefail
EP="${1:?identity domain URL}"; PROFILE="${2:-DEFAULT}"
OUT="access-review-$(date -u +%F).csv"
echo "group,member,member_type" > "$OUT"
for g in Administrators oci-sec-security-admins oci-sec-network-admins oci-sec-workload-admins oci-sec-auditors oci-sec-break-glass; do
  oci identity-domains groups list --endpoint "$EP" --profile "$PROFILE" \
    --filter "displayName eq \"$g\"" --attributes "displayName,members" --output json |
  jq -r --arg g "$g" '.data.resources[]?.members[]? | [$g, (.name // .display // .value), .type] | @csv' >> "$OUT"
done
echo "Wrote $OUT. Each group owner signs off every line, or the member is removed."
grep -q '"oci-sec-break-glass"' "$OUT" && echo "WARNING: oci-sec-break-glass has members. It must be empty outside an incident." || true
