# OCI-SEC.03 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document. Work in the home region.

## 3.1 Keycloak federation [steps 21–23]

**Fixed (S9):** the source's "Identity & Security → Federation → Add IdP, type IDCS" is the pre-2023 path. In identity-domain tenancies:

**In Keycloak:**

1. Create realm `agbabullc`.
2. **Clients → Create client**, type **SAML**:
   - Client ID: the OCI domain's **Provider ID**. Get it from OCI: **Domains → Default → Security → Identity providers → Export SAML metadata**; it's the `entityID`.
   - Valid redirect URI: the domain URL + `/*`.
3. In the client's **Client scopes → dedicated scope → Add mapper → Group list**:
   - SAML attribute name `groups`.
   - Full group path **off**.
4. **Realm settings → Endpoints → SAML 2.0 Identity Provider Metadata**: save the XML.
5. Create group `oci-admins` and a test user in it.

**In OCI:**

1. **Identity & Security → Domains → Default → Security → Identity providers → Add IdP → Add SAML IdP**.
2. Name `keycloak-agbabullc`. **Import identity provider metadata** = the Keycloak XML.
3. Map user identity: requested NameID format **Email address**. The IdP user attribute is the NameID, which maps to the domain user attribute **Primary email address**.
4. **Configure JIT**: enable **Just-in-time provisioning**, create new users and update existing ones.
   - Attribute mapping: email → primary email.
   - Group membership: **Assign group mapping**. IdP group attribute `groups`, mapping `oci-admins` → `oci-sec-auditors`.

   Map to the read-only group first, and prove it works before you map to anything stronger.
5. **Activate** the IdP. Then **Security → IdP policies → Default IdP policy → Add rule**, and add `keycloak-agbabullc` next to *Username-Password*.

   Keep local sign-in for your own admin account as a break-glass path.
6. Test in a private window.

## 3.2 Dynamic groups and their policy [steps 24–25]

1. **Domains → Default → Dynamic groups → Create**:
   - `oci-sec-workload-instances`, rule: `ALL {instance.compartment.id = '<oci-sec-workloads OCID>'}`
   - `oci-sec-ir-functions`, rule: `ALL {resource.type = 'fnfunc', resource.compartment.id = '<oci-sec-security OCID>'}`
2. Policy `oci-sec-dynamic-group-policy`, compartment root:
   ```
   Allow dynamic-group oci-sec-workload-instances to read secret-bundles in compartment oci-sec-security where target.secret.name = /app-*/
   Allow dynamic-group oci-sec-workload-instances to use keys in compartment oci-sec-security
   Allow dynamic-group oci-sec-workload-instances to read objects in compartment oci-sec-workloads
   Allow dynamic-group oci-sec-ir-functions to use instances in compartment oci-sec-workloads
   Allow dynamic-group oci-sec-ir-functions to manage network-security-groups in compartment oci-sec-network
   ```
   **Fixed:** the source grants `read secret-family` on the compartment. Naming the allowed secrets keeps a compromised instance from reading every secret in the vault.

## 3.3 Network source [step 26]

1. **Identity & Security → Network sources → Create** `oci-sec-corp-network`:
   - Public IP addresses: your office or VPN egress range(s).
   - Virtual cloud network: `oci-sec-hub-vcn`, IP range `10.0.0.0/16`.
2. Group `oci-sec-api-operators` in the Default domain.
3. Policy `oci-sec-api-operators-policy`, at root:
   ```
   Allow group oci-sec-api-operators to manage instance-family in compartment oci-sec-workloads where request.networkSource.name = 'oci-sec-corp-network'
   Allow group oci-sec-api-operators to read all-resources in compartment oci-sec-workloads where request.networkSource.name = 'oci-sec-corp-network'
   ```

**Fixed (S10):** the source says calls from outside the range "require MFA". A network source can't trigger MFA. It only makes the statement **not match**, so the call is denied. MFA is set in sign-on policies (OCI-SEC.07).
