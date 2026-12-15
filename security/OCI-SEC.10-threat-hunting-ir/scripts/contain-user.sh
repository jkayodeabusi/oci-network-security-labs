#!/usr/bin/env bash
# Contain a compromised identity-domain user: block sign-in, then remove EVERY credential type.
# Fixed (review S25): the doc deleted API keys only. Auth tokens, customer secret keys,
# SMTP credentials, OAuth client credentials and DB credentials are removed too.
# Command names checked against the OCI CLI 3.98 reference; the SCIM filter on user.value is not.
# Usage: ./contain-user.sh <domain_url> <user_name> [--apply] [profile]
#   Without --apply it only LISTS what it would do. Not run against a live tenancy.
set -euo pipefail
EP="${1:?identity domain URL}"; USER_NAME="${2:?user name}"
APPLY="${3:-}"; PROFILE="${4:-DEFAULT}"
run() { if [ "$APPLY" = "--apply" ]; then "$@"; else echo "DRY RUN: $*"; fi; }

UID_=$(oci identity-domains users list --endpoint "$EP" --profile "$PROFILE" \
  --filter "userName eq \"$USER_NAME\"" --attributes id --output json | jq -r '.data.resources[0].id // empty')
[ -n "$UID_" ] || { echo "User $USER_NAME not found"; exit 1; }
echo "User $USER_NAME = $UID_"

echo "1. Block sign-in (console and API)"
run oci identity-domains user patch --endpoint "$EP" --profile "$PROFILE" --user-id "$UID_" \
  --schemas '["urn:ietf:params:scim:api:messages:2.0:PatchOp"]' \
  --operations '[{"op":"replace","path":"active","value":false}]'

echo "2. Remove credentials of every type"
for kind in api-keys auth-tokens customer-secret-keys smtp-credentials o-auth2-client-credentials user-db-credentials; do
  ids=$(oci identity-domains "$kind" list --endpoint "$EP" --profile "$PROFILE" \
        --filter "user.value eq \"$UID_\"" --attributes id --output json 2>/dev/null | jq -r '.data.resources[]?.id')
  for id in $ids; do
    singular="${kind%s}"   # api-keys -> api-key etc.
    case "$kind" in o-auth2-client-credentials) singular="o-auth2-client-credential";; user-db-credentials) singular="user-db-credential";; esac
    id_flag="--${singular}-id"
    run oci identity-domains "$singular" delete --endpoint "$EP" --profile "$PROFILE" "$id_flag" "$id" --force
  done
  echo "   $kind: $(echo "$ids" | grep -c . || true) found"
done

cat <<'MSG'
3. Sessions: the OCI CLI has no command to revoke a domain user's active sessions. Deactivation
   blocks new sign-ins and token refresh; look on the user's page in the console for a sessions
   option, and treat any session still open as live until its token expires.
4. Restore any policy the user changed: compare with Terraform (OCI-SEC.01) and re-apply it.
MSG
