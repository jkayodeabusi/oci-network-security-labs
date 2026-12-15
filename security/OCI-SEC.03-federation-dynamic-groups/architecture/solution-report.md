# OCI-SEC.03 · Federation, dynamic groups and network sources

**Solution report** · status: built and validated offline (terraform validate) · not yet deployed to a tenancy · checks not run

**Interactive version:** [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.03-federation-dynamic-groups/architecture/solution-report.html) (paths, build phases, a step-by-step journey; click any service for its job here).

| | |
|---|---|
| **Company** | AgbabuLLC (fictional) |
| **The problem** | AgbabuLLC's staff should sign in with the corporate IdP, servers and functions need API access without keys on disk, and automation accounts must work only from the corporate network. |
| **What must stay true** | No local passwords for staff; instances read only app-* secrets; API operators' rights apply only from oci-sec-corp-network. |
| **Portfolio** | Security · project 3 of 10 |

---

## 1. The business scenario

Three identity problems turned up in one audit: people with OCI passwords nobody rotates, an API key copied onto a server, and an automation account that worked from a home network. This project replaces all three with federation, instance principals and a network source.

## 2. The journey, step by step

1. A staff member signs in on the Keycloak option of the OCI sign-in page.
2. The domain trusts the SAML assertion, creates the user on first sign-in and puts them in oci-sec-auditors.
3. A server in oci-sec-workloads matches the dynamic group's rule; it has no ~/.oci directory.
4. It reads app-db-password with --auth instance_principal. The same call for other-secret fails: the policy only allows app-*.
5. An automation account lists instances from the office and succeeds; from a phone hotspot it fails.

## 3. Architecture

```mermaid
flowchart LR
  subgraph g0["Corporate IdP (Keycloak)"]
    staff["Staff<br/>Keycloak user, group oci-admins"]
    kc["Keycloak<br/>SAML 2.0 IdP"]
  end
  subgraph g1["Tenancy · Default identity domain"]
    subgraph g2["oci-sec-workloads"]
      vm["Instance<br/>no ~/.oci"]
      dg["oci-sec-workload-instances<br/>dynamic group"]
    end
    subgraph g3["oci-sec-security"]
      secret["app-db-password<br/>OCI-SEC.04 secret"]
      other["other-secret<br/>NotAuthorizedOrNotFound"]
    end
    domain["Default domain<br/>SAML IdP + JIT"]
    auditors["oci-sec-auditors<br/>mapped from oci-admins"]
    dgpol["Dynamic group policy<br/>app-* secrets only"]
    laptop["Automation host<br/>corporate IP / hotspot"]
    netsrc["oci-sec-corp-network<br/>corp ranges + hub VCN"]
    apiops["oci-sec-api-operators"]
    apipol["Network-source policy<br/>request.networkSource.name"]
    fn["oci-sec-ir-functions<br/>used by OCI-SEC.10"]
  end
  staff -- "sign in" --> kc
  kc -- "SAML assertion" --> domain
  domain -- "JIT + group mapping" --> auditors
  vm -- "matches rule" --> dg
  dg --> dgpol
  vm -- "instance principal ✓" --> secret
  vm -. "✗ not app-*" .-> other
  dgpol -. "stop instances, edit NSGs" .-> fn
  laptop -- "from corp IP ✓" --> netsrc
  netsrc --> apiops
  apiops --> apipol
```

Colours in the interactive version: **Federation** (Staff sign in at Keycloak; the domain creates the user and maps the group.), **Instance principals** (Instances and functions call APIs as themselves; no keys on disk.), **Network source** (API operators' rights apply only from corporate ranges or the hub VCN.), **Denied** (Secrets outside app-*, and operator calls from outside the network source.).

## 4. What each service does here

| Service | Job here | Stops | The one setting |
|---|---|---|---|
| Staff | — | — | — |
| Keycloak | — | — | — |
| Default domain | Trusts Keycloak and creates users on first sign-in | — | Console 3.1: IdP metadata, JIT provisioning, group mapping oci-admins → oci-sec-auditors |
| oci-sec-auditors | What a federated staff member becomes | — | — |
| Instance | Calls OCI APIs with an instance principal | — | Member of oci-sec-workload-instances by compartment rule |
| oci-sec-workload-instances | Every instance in oci-sec-workloads | — | ALL {instance.compartment.id = '&lt;workloads&gt;'} |
| Dynamic group policy | Lets instances read secrets and use keys | Reading any secret not named app-* | read secret-bundles … where target.secret.name = /app-*/; IR functions may stop instances and edit NSGs |
| app-db-password | — | — | — |
| other-secret | — | — | — |
| Automation host | — | — | — |
| oci-sec-corp-network | Where API operators may call from | — | Public egress CIDRs plus the hub VCN as a virtual source list |
| oci-sec-api-operators | Automation accounts | — | — |
| Network-source policy | Grants rights only inside the network source | The same call from a hotspot | … where request.networkSource.name = 'oci-sec-corp-network' |
| oci-sec-ir-functions | — | — | — |

## 5. Build phases

| Phase | Build | Deliverable |
|---|---|---|
| 1 · Federation (console) | Keycloak SAML IdP, JIT provisioning, group mapping | Staff with no OCI passwords |
| 2 · Dynamic groups | oci-sec-workload-instances, oci-sec-ir-functions and their policy | API access with no keys |
| 3 · Network source | oci-sec-corp-network, oci-sec-api-operators and the conditional policy | Automation that only works from AgbabuLLC |

## 6. Checks

These come from the README's *Prove it* section. They haven't been run against a live tenancy yet.

| Check | What it shows | Expected | Result |
|---|---|---|---|
| 1 | oci secrets secret-bundle get … --auth instance_principal | Works; ~/.oci doesn't exist | not run yet |
| 2 | Same for other-secret | NotAuthorizedOrNotFound | not run yet |
| 3 | oci compute instance list from corp IP / hotspot | Works / fails | not run yet |
| 4 | Sign in through Keycloak | User appears in oci-sec-auditors (JIT) | not run yet |

## 7. Design rules

- Federation is console-only: it needs the IdP's metadata and a live test sign-in.
- The secret condition uses target.secret.name, so one dynamic group can't read every secret.
- The network source includes the hub VCN, so automation running inside OCI still works.

---

Why it's built this way: [ADR-001](adr-001-instance-principals.md) · [threat notes](threat-notes.md). Build it: [README](../README.md) · [console guide](../console-guide.md) · [Terraform](../terraform/). Fixes to the source document: [docs/source-review.md](../../../docs/source-review.md).
