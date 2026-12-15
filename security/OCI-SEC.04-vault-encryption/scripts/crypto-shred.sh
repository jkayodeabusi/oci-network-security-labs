#!/usr/bin/env bash
# Crypto-shredding demo: make every object in a bucket unreadable by disabling its key.
# Usage: ./crypto-shred.sh <key_ocid> <vault_management_endpoint> <namespace> [object] [profile]
#   key_ocid / endpoint: terraform output (shred key, NOT the master key)
# Not run against a live tenancy. Needs the OCI CLI.
set -euo pipefail
KEY="${1:?shred key OCID}"; EP="${2:?vault management endpoint}"; NS="${3:?namespace}"
OBJ="${4:-evidence.txt}"; PROFILE="${5:-DEFAULT}"
BUCKET=oci-sec-crypto-shred-demo

echo "1. Upload a test object"
echo "customer record $(date -u +%FT%TZ)" > /tmp/"$OBJ"
oci os object put -ns "$NS" -bn "$BUCKET" --file /tmp/"$OBJ" --name "$OBJ" --force --profile "$PROFILE" >/dev/null
oci os object get -ns "$NS" -bn "$BUCKET" --name "$OBJ" --file - --profile "$PROFILE"

echo "2. Disable the key (reversible: enable it again with 'oci kms management key enable')"
oci kms management key disable --key-id "$KEY" --endpoint "$EP" --profile "$PROFILE" \
  --wait-for-state DISABLED >/dev/null

echo "3. Try to read the object again: this should now FAIL"
if oci os object get -ns "$NS" -bn "$BUCKET" --name "$OBJ" --file - --profile "$PROFILE" 2>&1; then
  echo "Unexpected: object still readable (key state can take a few minutes to apply)."
else
  echo "Read refused: the data is unreadable without the key."
fi

cat <<'MSG'

To shred for good you would schedule deletion of the key (7-30 day wait, irreversible once done):
  oci kms management key schedule-deletion --key-id <key> --endpoint <endpoint> --time-of-deletion <RFC3339>
This script does NOT do that. To undo the demo:
  oci kms management key enable --key-id <key> --endpoint <endpoint>
MSG
