#!/usr/bin/env bash
# Re-runs every saved Path Analyzer test in a compartment and prints what it finds.
# Usage: ./run-path-tests.sh <compartment_ocid> [profile]
# Needs the OCI CLI and jq.
#
# Not run against a live tenancy. The command names come from the OCI CLI reference
# (vn-monitoring path-analysis get-path-analysis-persisted, work-request-result list). The CLI
# reference doesn't show the result JSON, so this prints any field with "reachability" in its
# name. If none shows up, open the test in the console (Network Command Center > Network Path
# Analyzer) for the verdict.
set -euo pipefail
COMP="${1:?compartment OCID}"
PROFILE="${2:-DEFAULT}"

oci vn-monitoring path-analyzer-test list --compartment-id "$COMP" --profile "$PROFILE" --all --output json |
jq -r '.data.items[] | "\(.id)\t\(."display-name")"' |
while IFS=$'\t' read -r id name; do
  wr=$(oci vn-monitoring path-analysis get-path-analysis-persisted \
        --path-analyzer-test-id "$id" --profile "$PROFILE" \
        --wait-for-state SUCCEEDED --wait-for-state FAILED --output json 2>/dev/null || true)
  wr_id=$(echo "$wr" | jq -r '.data.id // empty' 2>/dev/null || true)
  if [ -z "$wr_id" ]; then
    printf '%-60s  %s\n' "$name" "ERROR: analysis did not start"
    continue
  fi
  res=$(oci vn-monitoring work-request-result list --work-request-id "$wr_id" --profile "$PROFILE" --all --output json 2>/dev/null || echo '{}')
  verdict=$(echo "$res" | jq -r '[.. | objects | to_entries[] | select(.key | test("reachab"; "i")) | .value | tostring] | unique | join(",")')
  printf '%-60s  %s\n' "$name" "${verdict:-see console}"
done
