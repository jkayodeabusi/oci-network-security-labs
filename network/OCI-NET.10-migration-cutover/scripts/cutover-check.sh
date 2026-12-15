#!/usr/bin/env bash
# Go/no-go check before each cutover phase: every OCI-NET.10 gate alarm must be OK.
# Usage: ./cutover-check.sh <compartment_ocid> [profile]
# Exit 0 = GO, 1 = NO-GO. Needs the OCI CLI and jq. Not run against a live tenancy.
set -euo pipefail
COMP="${1:?compartment OCID}"
PROFILE="${2:-DEFAULT}"

status=$(oci monitoring alarm-status list-alarms-status --compartment-id "$COMP" \
  --profile "$PROFILE" --all --output json)
gates=$(echo "$status" | jq -r '.data[] | select(."display-name" | startswith("oci-net-gate-")) | "\(."display-name")\t\(.status)"')

if [ -z "$gates" ]; then
  echo "No gate alarms found. Apply OCI-NET.10 first."; exit 1
fi

echo "$gates" | column -t -s $'\t'
if echo "$gates" | grep -q FIRING; then
  echo; echo "NO-GO: at least one gate is firing."; exit 1
fi
echo; echo "GO: all gates OK."

# Check TTL from outside OCI, so you can see what resolvers really cache.
if [ -n "${WWW:-}" ]; then
  echo; echo "Public answer and TTL for $WWW:"; dig +noall +answer "$WWW" @1.1.1.1 || true
fi
