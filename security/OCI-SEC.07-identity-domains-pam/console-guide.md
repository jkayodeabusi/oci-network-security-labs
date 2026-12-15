# OCI-SEC.07 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

> ⚠️ **Lockout risk.** Before 7.3 and 7.4, open a **second** browser profile signed in as a tenancy administrator, and keep it open until you have tested the new settings from a third, private window. If a change locks you out, undo it from the second session.

## 7.1 Review the domain [step 41]

**Identity & Security → Domains → Default**. Note the domain type (Free / Oracle Apps / Premium) and the domain URL, then look at the **Users** count.

## 7.2 MFA factors [step 42]

**Default domain → Security → MFA**:

1. Enable the factors **Mobile app passcode**, **Mobile app notification**, **Security key (FIDO2)** and **Bypass code**. Leave SMS and email off: they're the weakest factors.
2. **Trusted devices**: off for admins. Max enrolled factors: 5.

## 7.3 Session settings [step 43]

**Default domain → Settings → Session settings**: session duration **60** minutes. Save, and test from a private window.

## 7.4 Sign-on rule for admins [step 44]

**Fixed (S19):** rules run in **priority order, 1 first**, and stop at the first rule that matches. The source says "higher number = higher priority", which is backwards. New domains already have *Security Policy for OCI Console* with MFA rules, so extend it rather than creating a rival policy.

1. **Default domain → Security → Sign-on policies → Security Policy for OCI Console → Sign-on rules → Add sign-on rule**:
   - Name `oci-sec-admins-mfa`.
   - Conditions: **User is a member of groups** `oci-sec-security-admins`, `oci-sec-network-admins`, `oci-sec-workload-admins`, `oci-sec-break-glass`.
   - **Exclude users**: your break-glass local admin account.
   - Action: allow access, **prompt for an additional factor**, every time. Re-authentication frequency 15 minutes. Factors: mobile app and FIDO2.
2. **Edit priority**: move `oci-sec-admins-mfa` **above** the catch-all rule, to priority 1.
3. **Activate**, then test from the private window as a member of `oci-sec-security-admins`.

## 7.5 Access review [step 45]

1. Run `scripts/export-privileged-members.sh <domain_url>`.
2. Send each group's lines to its owner. Every member is confirmed in writing or removed.
3. `oci-sec-break-glass` must be empty. If it isn't, find out why, through the audit log entries for *Add user to group*.

## 7.6 Dormant admins [step 46]

1. Run `scripts/dormant-admins.sh <domain_url> 90`.
2. For each user listed: **Users → user → Deactivate**. Don't delete: deactivating keeps the audit trail and can be reversed.
3. In the console, the same view is **Users → filter Last successful login**. The script makes it repeatable and limits it to the privileged groups.
