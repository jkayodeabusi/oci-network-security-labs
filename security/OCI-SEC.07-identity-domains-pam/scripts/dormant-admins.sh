#!/usr/bin/env bash
# Lists users in privileged groups who haven't signed in for N days (default 90).
# Usage: ./dormant-admins.sh <domain_url> [days] [profile]
#   domain_url: terraform output default_domain_url (https://idcs-....identity.oraclecloud.com)
# Read-only. Not run against a live tenancy. Needs the OCI CLI and jq (GNU date).
set -euo pipefail
EP="${1:?identity domain URL}"; DAYS="${2:-90}"; PROFILE="${3:-DEFAULT}"
CUTOFF=$(date -u -d "-${DAYS} days" +%Y-%m-%dT%H:%M:%SZ)
GROUPS_RE='^(Administrators|oci-sec-.*-admins|oci-sec-break-glass)$'
STATE='urn:ietf:params:scim:schemas:oracle:idcs:extension:userState:User'

oci identity-domains users list --endpoint "$EP" --profile "$PROFILE" --all \
  --attributes "userName,active,groups,${STATE}:lastSuccessfulLoginDate" --output json |
jq -r --arg cut "$CUTOFF" --arg re "$GROUPS_RE" --arg st "$STATE" '
  .data.resources[]
  | select([.groups[]?.display // empty | test($re)] | any)
  | (.[$st]."last-successful-login-date" // .[$st].lastSuccessfulLoginDate // "never") as $last
  | select($last == "never" or $last < $cut)
  | [.["user-name"] // .userName, (.active|tostring), $last, ([.groups[]?.display] | join(";"))] | @tsv' |
{ echo -e "user\tactive\tlast_login\tgroups"; cat; } | column -t -s $'\t'

echo
echo "Disable (don't delete) each dormant admin in the console: Domains > Default > Users > user > Deactivate."
