# OCI-SEC.09 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 9.1 Autonomous Database [step 51]

**Fixed (S15, S21):** choose one of two modes. The source's version (Always Free + customer key + public + inside the Maximum Security zone) can't be created.

**Always Free (default):**

1. **Oracle Database → Autonomous Database → Create**, compartment **`oci-sec-sandbox`**.
   - Name `oci-sec-adb`, database name `ocisecadb`, Transaction Processing, **Always Free** on.
   - Set the admin password and keep it in your password manager.
2. Network access: **Secure access from allowed IPs and VCNs only** → your public IP. Leave **Require mutual TLS** on.

**Paid private:**

1. Dynamic group `oci-sec-adb`: `ALL {resource.type = 'autonomousdatabase', resource.compartment.id = '<oci-sec-workloads OCID>'}`.

   Then this policy:
   ```
   Allow dynamic-group oci-sec-adb to use keys in compartment oci-sec-security
   Allow dynamic-group oci-sec-adb to use vaults in compartment oci-sec-security
   ```
2. Create the ADB in **`oci-sec-workloads`**: 2 ECPU, 20 GB.
   - Network: **Private endpoint access only**, VCN `oci-sec-spoke-vcn`, subnet `oci-sec-spoke-db`, NSG `oci-sec-nsg-db`.
   - **Encryption key: Encrypt using a customer-managed key**, vault `oci-sec-vault`, key `oci-sec-master-key`.

## 9.2 Seed data

**Database actions → SQL**, as ADMIN: paste [sql/01-seed.sql](sql/01-seed.sql) and **Run script**. Every value in it is synthetic.

## 9.3 Data Safe [steps 52–53]

1. **Oracle Database → Data Safe**. If it's not enabled, **Enable Data Safe**.
2. Paid private mode only: **Data Safe → Private endpoints → Create** `oci-sec-datasafe-pe`, VCN `oci-sec-spoke-vcn`, subnet `oci-sec-spoke-db`, NSG `oci-sec-nsg-db`.
3. **Target databases → Register → Autonomous Database** `oci-sec-adb`. Display name `oci-sec-adb-target`. Connectivity: public, or the private endpoint for paid mode.
4. **Security assessment → Target summary → oci-sec-adb-target → Assess now**. Then **Schedule**: weekly, Sunday, 02:00.

## 9.4 Sensitive data discovery [step 54]

**Data discovery → Create sensitive data model** `oci-sec-hr-sdm`:

- Target `oci-sec-adb-target`, schema **AGBABULLC_HR**.
- Sensitive types: **all**.
- **Collect, display and store sample data**: **off**. Real values shouldn't be copied into Data Safe.
- Run it, review the results, and accept the columns.

## 9.5 Masking (added: source S23)

**Data masking → Masking policies → Create** `oci-sec-hr-masking`:

- **Use sensitive data model**: `oci-sec-hr-sdm`. Each column gets a default format, for example a random number for salary and a fixed-format random value for card numbers.
- To run it: clone the ADB (**More actions → Create clone**), register the clone as a target, then **Mask sensitive data** on the **clone**.

## 9.6 Database Vault (paid mode, added: source S23)

Follow [sql/02-database-vault.sql](sql/02-database-vault.sql) step by step. It needs a database restart in the middle.

## 9.7 Retention on the audit bucket [step 55]

**Fixed (S3):** this only works because OCI-SEC.01 left versioning off.
**Fixed (S22):** create the rule, but **don't lock it**.

**Object storage → oci-sec-audit-logs → Retention rules → Create**:

- Name `oci-sec-audit-retention`, duration **365 days**.
- Leave **Enable retention rule lock** unticked.

A locked rule can't be deleted or shortened, ever, and the bucket can't be deleted until the last object ages out. The source's advice to lock at 90 days "to avoid being unable to delete the bucket" is backwards.
