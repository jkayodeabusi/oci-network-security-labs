# OCI-SEC.10 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 10.1 Hunting queries [steps 56–60]

**Logging Analytics → Log explorer**. Paste each query from [queries/](queries/) without the `#` lines, set the time range given in its comment, run it, then **Save as**:

| File | Save as |
|---|---|
| 01-privilege-escalation.ql | Privilege Escalation Detection |
| 02-external-api-access.ql | External API Access – High Volume |
| 03-mass-deletion.ql | Mass Resource Deletion |
| 04-reject-spike.ql | Network Rejection Spike |
| 05-key-use-after-hours.ql | Key Operations Outside Business Hours |

**Fixed (N16):** the source's queries use `bin()`, `EXTRACT_HOUR()` and `| where … in (…)` pipelines, which Logging Analytics rejects.
**Fixed (S24):** before you trust query 5, run it without the hour filter for a day when you know a key was used. If nothing comes back, Vault data-plane calls aren't in your audit log, and the query can't work.

To make one a detection: **Actions → Create detection rule**, every 10 minutes, with the OCI-SEC.06 topic as the target.

## 10.2 Detect [step 61]

From the alert email: note the principal, the time and the source IP. Run queries 1 and 2 for the hour around it.

## 10.3 Contain [step 62]

**Identity & Security → Domains → Default → Users → john.smith**:

1. **More actions → Deactivate**. This blocks console and API sign-in.
2. **Fixed (S25):** the source deletes only API keys. Open each tab and delete everything:
   - API keys
   - Auth tokens
   - Customer secret keys
   - SMTP credentials
   - OAuth 2.0 client credentials
   - Database passwords
3. Check the user's page for active sessions. The CLI has no session-revoke command, so treat any open session as live until its token expires.
4. Restore the policy the user changed: open it, compare it with OCI-SEC.01's Terraform, and put the statements back. Or simply re-apply OCI-SEC.01.

## 10.4 Investigate [step 63]

**Logging → Search**, with Logging Analytics or without:

- Custom filter: `search "<tenancy OCID>/_Audit_Include_Subcompartment" | where data.identity.principalName = 'john.smith' | sort by datetime asc`
- Time range: the last 7 days.
- **Download → JSON**. `scripts/collect-evidence.sh` does the same thing and adds a SHA-256.

Look closely at `GetObject` / `ListObjects` (possible exfiltration), `LaunchInstance` (persistence) and new API keys, auth tokens or users (more persistence).

## 10.5 Preserve [step 64]

1. **Object storage → Create bucket** `oci-sec-incident-<YYYYMMDD>` in `oci-sec-security`, private, versioning **off**.
2. **Retention rules → Create**: duration 7 years. **Fixed (S22):** don't lock it in a lab. Locking is permanent. A real incident may need it, so make that call with legal counsel.
3. Upload the evidence JSON and its `.sha256`.
4. The audit bucket (`oci-sec-audit-logs`) is already protected by OCI-SEC.09's retention rule.

## 10.6 Recover and harden [step 65]

1. Find the leak vector (phishing, a key committed to code, a shared laptop) before re-enabling anything.
2. Re-activate the user with **MFA** (OCI-SEC.07) and membership in a group whose rights are tied to `oci-sec-corp-network` (OCI-SEC.03).
3. Write a short post-incident note: timeline, root cause, what's changed.
