# OCI-SEC.06 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 6.1 Logs [step 36]

1. **Logging → Log groups → Create** `oci-sec-security-logs` in `oci-sec-security`.
2. **Enable service log** twice: service **Flow logs**, subnet `oci-sec-spoke-app`, then `oci-sec-spoke-db`. Category All, retention 90 days.

**Fixed (S17):** skip the source's "Enable service log → Audit". Audit is always on, and its logs are already in `_Audit`.

## 6.2 Archive and SIEM export [step 37]

**Connector hub → Create connector** `oci-sec-flow-archive` in `oci-sec-security`:

- Source Logging: log group `oci-sec-security-logs`.
- Target Object Storage: bucket `oci-sec-audit-logs`, prefix `logs/`.

The OCI-SEC.01 connector policy already lets connectors in this compartment write to the bucket.

## 6.3 Topic [step 38]

Home region: **Notifications → Create topic** `oci-sec-security-alerts`. Then **Create subscription**: Email. Confirm the email.

## 6.4 Events rules [replaces step 39]

**Fixed (S18):** the source makes alarms on audit "metrics" that don't exist. Use Events rules.

Home region, compartment **root** → **Observability & Management → Events service → Rules → Create rule**. Action **Notifications** → topic `oci-sec-security-alerts`.

| Rule | Service → event types |
|---|---|
| `oci-sec-iam-policy-changes` | Identity → Policy – Create, Policy – Update, Policy – Delete |
| `oci-sec-iam-group-changes` | Identity → Group – Create/Update/Delete, Add User to Group, Remove User from Group |
| `oci-sec-idp-changes` | Identity → Identity Provider – Create/Update/Delete, Idp Group Mapping – Create/Update/Delete |
| `oci-sec-vault-key-deletion` | Key Management → Schedule Key Deletion – Begin, Schedule Vault Deletion – Begin |
| `oci-sec-network-gateway-changes` | Networking → Internet Gateway – Create/Delete, Security List – Update, NSG security rules – Update, Route Table – Update |

Pick the event types from the console's list rather than typing them. The console shows exactly what each service emits.

## 6.5 Root-compartment writes

1. Policy `oci-sec-sch-to-ons`, at root:
   ```
   Allow any-user to use ons-topics in compartment oci-sec-security where all {request.principal.type='serviceconnector', request.principal.compartment.id='<oci-sec-security OCID>'}
   ```
2. **Connector hub → Create** `oci-sec-root-write-alerts`, in the home region:
   - Source Logging: compartment **root**, log group **_Audit**. Not `_Audit_Include_Subcompartment`: the point is the root compartment only.
   - Task **Log filter**:
     `data.request.action = 'POST' or data.request.action = 'PUT' or data.request.action = 'PATCH' or data.request.action = 'DELETE'`
   - Target **Notifications** → `oci-sec-security-alerts`. Tick **Format messages**.

## 6.6 Logging Analytics (optional) [step 40]

1. Onboard Logging Analytics (check pricing first). Create log group `oci-sec-soc`.
2. Connector `oci-sec-logs-to-la`:
   - Sources: root `_Audit_Include_Subcompartment`, and `oci-sec-security-logs`.
   - Target: Logging Analytics `oci-sec-soc`.
3. Save the three searches in [queries/](queries/).

## 6.7 Check

Run the README's *Prove it* table.
