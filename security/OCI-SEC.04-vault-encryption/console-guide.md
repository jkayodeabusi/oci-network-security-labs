# OCI-SEC.04 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document. Compartment `oci-sec-security`.

## 4.1 Vault and key [steps 27–28]

1. **Identity & Security → Vault → Create vault**: `oci-sec-vault`.
   **Fixed (S11):** leave **Make it a virtual private vault** unticked. That option bills per hour for a dedicated HSM partition and takes 7–30 days to delete.
2. Open the vault → **Master encryption keys → Create key**:
   - Name `oci-sec-master-key`, protection mode **HSM**.
   - Algorithm AES, length **256 bits**.
3. Create a second key, `oci-sec-shred-demo-key`, with the same settings. It's used only for 4.4.

## 4.2 Let services use the key [step 29]

**Fixed (S12):** the source goes straight to "edit bucket → choose key", which fails until the service is allowed to use it.

Policy `oci-sec-key-service-policy`, compartment root:
```
Allow service objectstorage-<region> to use keys in compartment oci-sec-security
Allow service blockstorage to use keys in compartment oci-sec-security
```

Then **Object storage → oci-sec-audit-logs → Encryption key → Assign**: vault `oci-sec-vault`, key `oci-sec-master-key`.

## 4.3 Secret [step 30]

**Fixed (S13):** don't type the password. Let the Vault generate it.

1. Vault → **Secrets → Create secret**: name `app-db-password`, encryption key `oci-sec-master-key`.
2. **Secret type template**: tick **Generate secret automatically**.
   - Type **Passphrase**, template **DBPASSWORD**, length 24.
3. **Secret rules**:
   - Expiry: secret version expiry interval **90 days**. Don't block content retrieval on expiry in the lab.
   - Reuse: **Enforce on deleted secret versions**.

## 4.4 Crypto-shredding demo

1. **Object storage → Create bucket** `oci-sec-crypto-shred-demo` in `oci-sec-workloads`. Encryption: **Encrypt using customer-managed keys** → `oci-sec-shred-demo-key`.
2. Upload any small text file and download it, which works.
3. Vault → `oci-sec-shred-demo-key` → **Disable**. Wait 1–2 minutes, then download again. It fails.
4. **Enable** the key again. True shredding would be **Delete key**, which schedules deletion after 7–30 days and can't be undone after that. Don't do it on a key that protects anything you need.
