# OCI-SEC.07 · Identity domains and privileged access: architecture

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

## Trust boundaries

1. **Console:** MFA and a 60-minute session for every admin.

## Optional and paid parts (switches default off)

- None; everything here is free.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.07-identity-domains-pam/architecture/solution-report.html).
