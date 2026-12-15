# OCI-SEC.05 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document. Home region.

## 5.1 Enable Cloud Guard [step 31]

1. **Identity & Security → Cloud Guard → Enable Cloud Guard**.
2. **Fixed (S16):** on the policies page, tick **Create policies** for every statement listed. That's 22 `allow service cloudguard to …` statements, the same as `oci-sec-cloudguard-service-policy` in the Terraform. Without them, detectors run blind.
3. Reporting region: your home region.

## 5.2 Custom detector and responder [step 33]

1. **Cloud Guard → Recipes → Detector recipes** → *OCI Configuration Detector Recipe (Oracle managed)* → **Clone**: `oci-sec-config-detector`, compartment `oci-sec-security`.
2. In the clone, open rule **Bucket is public** → risk level **Critical**, enabled.
3. **Responder recipes** → *OCI Responder Recipe* → **Clone**: `oci-sec-responder`. Enable the rule **Make bucket private**.

## 5.3 Target [step 32]

**Targets → Create target** `oci-sec-sandbox-target`:

- Compartment to monitor: `oci-sec-sandbox`.
- Detector recipes:
  - `oci-sec-config-detector`
  - **OCI Activity Detector Recipe**
  - **OCI Threat Detector Recipe**

  **Fixed (S16):** the source adds only the configuration recipe.
- Responder recipe: `oci-sec-responder`. Then target → responder rules → **Make bucket private** → Edit → **Execute automatically**.

**Fixed:** the source creates one tenancy-wide target. Here the auto-fixing target covers sandbox, where you'll break things on purpose, and the security zone guards workloads.

## 5.4 Security zone [step 34]

1. **Identity & Security → Security zones → Create security zone**: `oci-sec-workloads-zone`.
2. Recipe: **Maximum Security Recipe** (Oracle managed). Compartment `oci-sec-workloads`.

**Fixed (S15):** the source later creates a **public Always Free ADB in workloads** (P9), which this zone forbids. In this repo, OCI-SEC.09's free mode uses sandbox, and its paid mode is private with a vault key.

## 5.5 Vulnerability scanning [step 35]

1. Policy `oci-sec-vss-service-policy`, at root:
   ```
   Allow service vulnerability-scanning-service to manage instances in tenancy
   Allow service vulnerability-scanning-service to read compartments in tenancy
   Allow service vulnerability-scanning-service to read vnics in tenancy
   Allow service vulnerability-scanning-service to read vnic-attachments in tenancy
   ```
2. **Observability & Management → Vulnerability scanning → Scan recipes → Create**, type Compute: `oci-sec-host-scan`.
   - **Fixed (S14):** port scanning **Standard**. The levels are None, Light and Standard; there's no "Full".
   - Agent-based scanning **On**, vendor Oracle.
   - **CIS benchmark** scan: Medium.
   - Schedule weekly, Sunday.
3. **Targets → Create** `oci-sec-scan-workloads` (compartment `oci-sec-workloads`) and `oci-sec-scan-sandbox` (`oci-sec-sandbox`), recipe `oci-sec-host-scan`.

## 5.6 Check

Run the README's *Prove it* table. The public-bucket test is the one to record.
