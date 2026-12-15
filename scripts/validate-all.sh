#!/usr/bin/env bash
# Runs terraform fmt -check and validate on every project, offline (no OCI credentials needed).
# Usage: ./scripts/validate-all.sh            (from the repo root)
set -uo pipefail
cd "$(dirname "$0")/.."
export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$HOME/.terraform.d/plugin-cache}"
mkdir -p "$TF_PLUGIN_CACHE_DIR"
fail=0
for d in network/OCI-NET.*/terraform security/OCI-SEC.*/terraform; do
  name=$(basename "$(dirname "$d")")
  if ! terraform -chdir="$d" fmt -check -recursive >/dev/null; then echo "FMT   $name"; fail=1; continue; fi
  if ! terraform -chdir="$d" init -backend=false -input=false >/dev/null 2>&1; then echo "INIT  $name"; fail=1; continue; fi
  if out=$(terraform -chdir="$d" validate -no-color 2>&1); then echo "OK    $name"; else echo "FAIL  $name"; echo "$out" | head -20; fail=1; fi
done
exit $fail
