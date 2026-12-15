# OCI-NET.07 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 7.1 DR hub, in the DR region [steps 50–51]

Switch the console region to `eu-frankfurt-1`.

1. Create VCN `oci-net-dr-hub`, CIDR `10.200.0.0/16`, DNS label `drhub`.
2. NAT gateway `oci-net-dr-hub-nat`. Service gateway `oci-net-dr-hub-sgw` (All … Services).
3. DRG `oci-net-dr-drg`.
4. Security list `oci-net-dr-hub-sl`: ingress all from 10.0.0.0/8; egress all.
5. Route table `oci-net-dr-hub-fw-rt`:
   - 10.0.0.0/8 → DRG `oci-net-dr-drg`
   - 0.0.0.0/0 → NAT
   - All … Services → SGW

   **Fixed (N17):** the source never adds the route back to the primary ranges.
6. Subnet `oci-net-dr-hub-fw`, 10.200.0.0/24, private, using that route table and security list.

## 7.2 Remote peering [steps 52–53]

1. DR region: **DRG oci-net-dr-drg → Remote peering connection attachments → Create**. Name `oci-net-rpc-dr`. Copy its **OCID**.
2. Primary region (`uk-london-1`): **DRG oci-net-shared-drg → Remote peering connection attachments → Create** `oci-net-rpc-primary`.
3. Open `oci-net-rpc-primary` → **Establish connection**: region `eu-frankfurt-1`, paste the DR RPC OCID.
4. Wait 2–5 minutes until both show **Peered**.

## 7.3 DRG routing [step 54]

Primary region:

1. Open `oci-net-drg-rt-from-hub` → **Add route rule**: 10.200.0.0/16 → next hop **Remote peering connection** `oci-net-rpc-primary`.
2. **Create DRG route table** `oci-net-drg-rt-from-rpc`, with rules 10.20.0.0/16 → `hub-attach` and 10.21.0.0/16 → `hub-attach`.
3. Open the RPC attachment `oci-net-rpc-primary` → **Edit** → DRG route table `oci-net-drg-rt-from-rpc`. Rename the attachment `rpc-to-dr` if you like.

   **Fixed:** without this step, traffic from DR goes straight to the spokes, skipping the inspection point. Replies would then take a different path from requests.
4. In OCI-NET.03's `oci-net-hub-fw-rt`, add 10.200.0.0/16 → DRG.

DR region:

1. **DRG oci-net-dr-drg → DRG route tables → Create** `oci-net-dr-drg-rt-from-vcn`: 10.0.0.0/8 → next hop the RPC attachment.
2. **VCN attachments → Create** `dr-hub-attach` for `oci-net-dr-hub`, DRG route table `oci-net-dr-drg-rt-from-vcn`.

## 7.4 DNS failover [step 55]

**Fixed (N13):** the steering policy is already **Failover** (OCI-NET.05). Once a DR load balancer exists, open the policy and replace the `secondary` answer `192.0.2.10` with its IP.

## 7.5 Check

Path Analyzer (primary region): source IP 10.20.0.10, destination IP 10.200.0.10, TCP 8080. It should show the RPC hop.
