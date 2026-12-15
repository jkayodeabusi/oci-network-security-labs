# OCI-NET.02 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 2.1 CPE [step 11]

1. **Networking → Customer connectivity → Customer-premises equipment → Create CPE**.
2. Name `oci-net-onprem-cpe`. Public IP: your router's public IP.
   **Fixed (N2):** if you don't have a peer, `203.0.113.1` lets the objects build, but the tunnels will never come UP.
3. Vendor **Cisco**, platform **ASA (policy-based or route-based, IKEv2)**, or whatever your device is. This only picks which config template OCI generates. Then **Create CPE**.

## 2.2 IPSec connection [step 12]

1. **Networking → Customer connectivity → Site-to-Site VPN → Create IPSec connection**.
2. Name `oci-net-ipsec-vpn`. CPE `oci-net-onprem-cpe`. DRG `oci-net-shared-drg`.
3. Routes to your on-premises network: leave this **empty**, because the tunnels use BGP. OCI asks for at least one static route only if a tunnel uses static routing.
4. **Show advanced options** for each tunnel:
   - Tunnel 1 `oci-net-ipsec-tunnel-1`: IKE version **IKEv2**, routing **BGP dynamic routing**, customer BGP ASN `65000`, inside interfaces: Oracle `10.10.0.1/30`, customer `10.10.0.2/30`.
   - Tunnel 2 `oci-net-ipsec-tunnel-2`: IKEv2, BGP, ASN `65000`, Oracle `10.10.0.5/30`, customer `10.10.0.6/30`.
   - Shared secret: leave it blank and OCI generates one per tunnel.
5. **Create IPSec connection**. Note the two **Oracle VPN IP addresses**, then open **CPE configuration helper** and give the output to the on-prem team.

**Fixed:** the source sets BGP per tunnel afterwards (steps 13–14). Setting it at creation is the same thing in one pass, and both still work.

## 2.3 Route on-prem traffic from the VCNs [step 15]

1. **Networking → VCNs → oci-net-prod-vcn → Route tables → oci-net-prod-private-rt → Add route rules**.
2. Target **Dynamic routing gateway**, destination `192.168.0.0/16`.
3. Do the same on `oci-net-nonprod-private-rt`.

**Fixed (N1):** this rule is **required**. BGP teaches the DRG about 192.168.0.0/16, but it never teaches a VCN route table.

## 2.4 FastConnect (optional) [step 16]

Only do this if you have a FastConnect partner account, because it bills port-hours.

1. **Networking → Customer connectivity → FastConnect → Create FastConnect**.
2. **FastConnect Partner**, then pick your provider.
3. Virtual circuit: **Private**, DRG `oci-net-shared-drg`, bandwidth `1 Gbps`, name `oci-net-fastconnect-primary`.
4. **Fixed (N3):** you don't choose the VLAN. BGP addresses are asked for only if the provider is Layer 2; a Layer 3 provider manages BGP itself.
5. Give the **OCID** to the provider. The circuit shows *Pending provider* until they provision it.

## 2.5 Check

- **Site-to-Site VPN → oci-net-ipsec-vpn → Tunnels**: two tunnels, both **BGP**.
- With a real peer, after a few minutes: IPSec status **Up**, BGP status **Up**.
- DRG → **DRG route tables** → the VCN attachments' table → **Get all route rules**: the on-prem prefixes appear, learned over IPSec.
