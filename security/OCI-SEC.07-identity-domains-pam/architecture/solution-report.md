# OCI-SEC.07 · Identity domains and privileged access

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.07-identity-domains-pam/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | Obattin Inc. (fictional) |
| **The problem** | Obattin's auditors asked: does every human use MFA, do admin sessions expire quickly, and can you prove who holds admin rights and that nobody has a dormant admin account? |
| **What must stay true** | MFA for every admin; console sessions 60 min; 15-minute re-auth for admin groups; break-glass has no members; dormant admins listed. |
| **Portfolio** | Security · project 7 of 10 |

---

## 1. The business scenario

These settings decide whether anyone can sign in, including you, and a wrong sign-on policy can lock every administrator out. So they're changed by hand in the console with a second session kept open as the escape route. Terraform only reads: it finds the Default domain and lists the members of privileged groups for the quarterly review.

## 2. The journey, step by step

1. A test user in oci-sec-security-admins signs in from a private window.
2. The sign-on rule matches an admin group, so MFA enrolment is required, then a TOTP prompt.
3. They reach the console. After 61 idle minutes they're signed out.
4. Terraform reads the domain and lists every privileged group's members.
5. The export script writes access-review-DATE.csv; break-glass has no rows.
6. The dormant script lists privileged users with no sign-in for 90 days.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Default identity domain"]
    signon["Sign-on rule<br/>admin groups: MFA, 15-min re-auth"]
    mfa["MFA factors<br/>TOTP · FIDO2 · bypass codes"]
    session["Session policy<br/>480 → 60 min"]
    console(("OCI console"))
    groups["Privileged groups<br/>oci-sec-*-admins, break-glass"]
    tf["terraform output<br/>privileged_members · read-only"]
    export["export-privileged-members.sh<br/>access-review-DATE.csv"]
    dormant["dormant-admins.sh<br/>no sign-in for 90 days"]
    owners["Review owner"]
  end
  admin["Admin"]
  admin -- "sign in" --> signon
  signon -- "MFA required" --> mfa
  mfa --> session
  session -- "60-min session" --> console
  groups --> tf
  tf --> export
  tf --> dormant
  export -- "CSV" --> owners
  dormant -- "list" --> owners
```

Colours in the interactive version: **Sign-in** (Admin → sign-on rule → MFA → 60-minute session → console.), **Access review** (Read-only Terraform and two scripts produce the evidence for the auditors.), **Dormant accounts** (Privileged users with no sign-in for 90 days go on the deactivation list.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| Admin | — | — | — |
| Sign-on rule | Decides when MFA is required | — | Console 7.4; keep a second session open while editing |
| MFA factors | Second factor for every human | — | Console 7.2: Oracle Mobile Authenticator TOTP, FIDO2 keys, backup bypass codes |
| Session policy | Signs idle sessions out | — | Console 7.3: session duration 60 minutes |
| OCI console | — | — | — |
| Privileged groups | From OCI-SEC.01 | — | — |
| terraform output | Finds the Default domain and lists privileged members | Terraform changing sign-in behaviour | — |
| export-privileged-members.sh | Quarterly access review evidence | — | oci-sec-break-glass must have no rows |
| dormant-admins.sh | Deactivation list | Forgotten admin accounts | — |
| Review owner | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · MFA factors | TOTP, FIDO2, bypass codes (console 7.2) | A second factor for everyone |
| 2 · Session length | Console session 480 → 60 minutes (7.3) | Idle admins signed out |
| 3 · Sign-on rule | Admin groups must use MFA with a 15-minute re-auth window (7.4) | Admins re-prove who they are |
| 4 · Evidence | terraform output privileged_members, export and dormant scripts | Quarterly review in a CSV |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| 1 | Sign in as an admin from a private window | MFA enrolment, then TOTP | not run yet |
| 2 | Leave the console idle 61 minutes | Signed out | not run yet |
| 3 | ./scripts/export-privileged-members.sh &lt;domain_url&gt; | CSV; break-glass empty | not run yet |
| 4 | ./scripts/dormant-admins.sh &lt;domain_url&gt; 90 | Deactivation list | not run yet |

## 7. Design rules

- Sign-in settings are changed by hand, one at a time, with a second session kept open.
- Terraform only reads in this project.
- MFA and sign-on policies are in the free identity domain type.

---

Why it's built this way: [ADR-001](adr-001-console-for-sign-on.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
