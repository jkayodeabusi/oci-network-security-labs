# OCI-SEC.01 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document. Work in the **home region**.

## 1.1 Compartments [steps 1–3]

**Fixed (S1):** create all four as **siblings** under the root, or under one parent of your choice. Don't nest them. A policy on a parent compartment applies to everything below it, so a nested chain hands the security admins' rights to every lower tier.

**Identity & Security → Compartments → Create compartment**, four times, each with parent = root:

| Name | Description |
|---|---|
| `oci-sec-security` | Vault, keys, Cloud Guard, audit export |
| `oci-sec-network` | VCNs, DRG, gateways, load balancers, DNS |
| `oci-sec-workloads` | Production compute, databases, application services |
| `oci-sec-sandbox` | Development and test. No production data. |

## 1.2 Groups [step 4]

**Identity & Security → Domains → Default → User management → Groups → Create group**, five times. Add **no members**.

`oci-sec-security-admins`, `oci-sec-network-admins`, `oci-sec-workload-admins`, `oci-sec-auditors`, `oci-sec-break-glass`

## 1.3 Policies [steps 5–6]

**Identity & Security → Policies**, compartment **root** → **Create policy** → **Show manual editor**. Replace `<security>`, `<network>` and `<workloads>` with each compartment's name. With siblings directly under root, the name works. Under a parent, use `id <OCID>`.

`oci-sec-security-admins-policy`
```
Allow group oci-sec-security-admins to manage vaults in compartment oci-sec-security
Allow group oci-sec-security-admins to manage keys in compartment oci-sec-security
Allow group oci-sec-security-admins to manage secret-family in compartment oci-sec-security
Allow group oci-sec-security-admins to manage cloud-guard-family in tenancy
Allow group oci-sec-security-admins to manage vss-family in tenancy
Allow group oci-sec-security-admins to manage logging-family in compartment oci-sec-security
Allow group oci-sec-security-admins to manage serviceconnectors in compartment oci-sec-security
Allow group oci-sec-security-admins to read audit-events in tenancy
Allow group oci-sec-security-admins to read all-resources in tenancy
```
**Fixed:** the source's `manage audit-events` grants nothing beyond `read` (Oracle's audit policy reference). `cloud-guard-family` already includes `security-zone` and `security-recipe`.

`oci-sec-network-admins-policy`
```
Allow group oci-sec-network-admins to manage virtual-network-family in compartment oci-sec-network
Allow group oci-sec-network-admins to manage load-balancers in compartment oci-sec-network
Allow group oci-sec-network-admins to manage network-load-balancers in compartment oci-sec-network
Allow group oci-sec-network-admins to manage dns in compartment oci-sec-network
Allow group oci-sec-network-admins to manage waas-family in compartment oci-sec-network
Allow group oci-sec-network-admins to use keys in compartment oci-sec-security
Allow group oci-sec-network-admins to read virtual-network-family in tenancy
```

`oci-sec-workload-admins-policy`
```
Allow group oci-sec-workload-admins to manage instance-family in compartment oci-sec-workloads
Allow group oci-sec-workload-admins to manage volume-family in compartment oci-sec-workloads
Allow group oci-sec-workload-admins to manage object-family in compartment oci-sec-workloads
Allow group oci-sec-workload-admins to manage autonomous-database-family in compartment oci-sec-workloads
Allow group oci-sec-workload-admins to use virtual-network-family in compartment oci-sec-network
Allow group oci-sec-workload-admins to use keys in compartment oci-sec-security
Allow group oci-sec-workload-admins to read secret-bundles in compartment oci-sec-security
```

`oci-sec-auditors-policy`
```
Allow group oci-sec-auditors to inspect all-resources in tenancy
Allow group oci-sec-auditors to read audit-events in tenancy
Allow group oci-sec-auditors to read buckets in tenancy
Allow group oci-sec-auditors to read objectstorage-namespaces in tenancy
Allow group oci-sec-auditors to read cloud-guard-family in tenancy
```

`oci-sec-break-glass-policy`
```
Allow group oci-sec-break-glass to manage all-resources in tenancy
```

## 1.4 Tags [step 7]

1. **Governance → Tag namespaces → Create**, compartment root: `oci-sec-tags`.
2. Tag key definitions:
   - `Environment`: **Cost tracking** on. Value type **List**: `prod`, `nonprod`, `sandbox`.
   - `Owner`: static value.
   - `ManagedBy`: list `terraform`, `resource-manager`, `console`.

## 1.5 Audit bucket [step 8]

**Storage → Buckets**, compartment `oci-sec-security` → **Create bucket**:

- Name `oci-sec-audit-logs`, tier Standard.
- **Fixed (S3):** leave **Object versioning off**. OCI-SEC.09 adds a retention rule, and retention rules can't be added to a versioned bucket.
- **Emit object events** on. Encryption: Oracle-managed for now (OCI-SEC.04 switches it).
- **Fixed (S2):** visibility stays **Private**. OCI has one setting, not four checkboxes.

Then:

1. **Fixed (S4):** a root policy `oci-sec-objectstorage-service-policy`:
   `Allow service objectstorage-<region> to manage object-family in compartment oci-sec-security`. Without it, lifecycle rules silently never run.
2. Bucket → **Lifecycle policy rules → Create**, both with object name prefix `audit/`:
   - `archive-after-90-days`: move to Archive at 90 days.
   - `delete-after-365-days`: delete at 365 days.

## 1.6 Audit export [step 9]

**Fixed (S5):** "leave the log group blank" doesn't select audit logs. Audit lives in `_Audit`. The tenancy-wide version is `_Audit_Include_Subcompartment` in the root.

1. **Analytics & AI → Connector hub → Create connector** `oci-sec-audit-connector`, in compartment `oci-sec-security`.
   - Source **Logging**: compartment **root**, log group **_Audit_Include_Subcompartment**.
   - Target **Object Storage**: bucket `oci-sec-audit-logs`, object name prefix `audit/`, batch rollover 100 MB / 60 seconds.
2. Accept **Create default policy**. The policy the wizard writes is equivalent to `oci-sec-sch-audit-to-bucket` in the Terraform.

## 1.7 Check

Work through the README's *Prove it* table.
