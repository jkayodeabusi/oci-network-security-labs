# OCI-SEC.03 · Federation, dynamic groups and network sources: architecture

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

## Trust boundaries

1. **Staff:** authenticated by Keycloak, authorised by group mapping.
2. **Workloads:** instance principals scoped by name condition.
3. **Automation:** rights only inside oci-sec-corp-network.

## Optional and paid parts (switches default off)

- Federation needs a SAML IdP you control (a local Keycloak in Docker works).

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.03-federation-dynamic-groups/architecture/solution-report.html).
