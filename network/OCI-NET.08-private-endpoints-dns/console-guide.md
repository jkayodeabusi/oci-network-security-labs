# OCI-NET.08 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 8.1 NSG for endpoints

In `oci-net-prod-vcn`, create NSG `oci-net-prod-nsg-endpoints` with these rules:

- Ingress TCP 443 from 10.0.0.0/16.
- Ingress UDP 53 from 10.0.0.0/16.
- Egress all.

## 8.2 Object Storage private endpoint [steps 56–57]

1. **Networking → Private access gateways → Private endpoints**, or **Storage → Object storage → Private endpoints → Create**.
   - Name `oci-net-objstore-pe`, prefix `ocinetpe`.
   - Subnet `oci-net-prod-app`, NSG `oci-net-prod-nsg-endpoints`.
   - Access targets: namespace = yours, compartment `*`, bucket `*`.
2. **Fixed (N19):** **don't** create a private DNS record for `objectstorage.<region>.oraclecloud.com`. The endpoint has its own FQDN, shown on its details page. Clients use that name, and OCI resolves it privately inside the VCN. Overriding the public name would push every bucket call, in every namespace, through this endpoint.

## 8.3 Private ADB [steps 58–59]

**Fixed (N20):** Always Free ADB can't use a private endpoint. Either create a **paid** ADB here (⚠️ billed), or skip this section.

1. **Oracle Database → Autonomous Database → Create**: `oci-net-adb`.
   - Workload Transaction Processing. ECPU 2, storage 20 GB. Set an admin password.
   - Network access: **Private endpoint access only**. VCN `oci-net-prod-vcn`, subnet `oci-net-prod-db`, NSG `oci-net-prod-nsg-db`, hostname prefix `adbprivate`.
   - Untick **Require mutual TLS**, so TLS works with the private endpoint.
2. Copy the private endpoint IP. In the private view `oci-net-private-view` → zone `internal.example.com`, add the A record `adb.internal.example.com` → that IP. Then **Publish**.

## 8.4 Hybrid DNS [step 60]

**Fixed (N21):** the source adds a forwarding rule without an endpoint to forward from.

1. **Networking → VCNs → oci-net-prod-vcn → DNS resolver → Endpoints → Create endpoint**.
   - Name `oci_net_forwarder`, type **Forwarding**.
   - Subnet `oci-net-prod-app`, forwarding IP `10.0.1.53`, NSG `oci-net-prod-nsg-endpoints`.
2. **Rules → Manage rules → Add**:
   - Condition **Domains**: `corp.example.local`.
   - Source endpoint `oci_net_forwarder`.
   - Destination IP `192.168.1.53`.

   The on-prem DNS server is reached over the OCI-NET.02 VPN, and the on-prem firewall must allow UDP/TCP 53 from 10.0.1.53.

## 8.5 Check

Run the `dig` commands in the README from an instance in the prod VCN.
