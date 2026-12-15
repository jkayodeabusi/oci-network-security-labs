# OCI-NET.03 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 3.1 Hub VCN [step 17]

1. Create VCN `oci-net-hub`, CIDR `10.100.0.0/16`, DNS label `hub`.
2. Gateways:
   - NAT `oci-net-hub-nat`
   - Internet gateway `oci-net-hub-igw` (for later public services; no subnet uses it here)
   - Service gateway `oci-net-hub-sgw` (All … Services)
3. Security list `oci-net-hub-sl`: ingress all from 10.0.0.0/8, ICMP 3,4 from anywhere; egress all.
4. Subnets, both private:
   - `oci-net-hub-fw-subnet`, 10.100.0.0/24
   - `oci-net-hub-shared-subnet`, 10.100.1.0/24
   Leave the route table as the default for now.

## 3.2 The forwarding VM (inspection point)

**Fixed (X2):** the source sends spoke traffic to the hub, but nothing in the hub forwards it. A DRG attachment's VCN route table can only point to a private IP.

1. **Compute → Instances → Create instance**.
   - Name `oci-net-hub-router`.
   - Image Oracle Linux 9, shape VM.Standard.A1.Flex with 1 OCPU and 2 GB.
   - Subnet `oci-net-hub-fw-subnet`. **Manually assign private IPv4 address** `10.100.0.10`. No public IP.
   - **Show advanced options → Management → Paste cloud-init script**:
     ```bash
     #!/bin/bash
     echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-forward.conf
     sysctl --system
     systemctl disable --now firewalld
     ```
2. When it's running, open **Attached VNICs → primary VNIC → Edit** and tick **Skip source/destination check**.

## 3.3 Hub route tables [step 22]

| Name | Rules | Attach to |
|---|---|---|
| `oci-net-hub-fw-rt` | 0.0.0.0/0 → NAT `oci-net-hub-nat`; All … Services → SGW; 10.20.0.0/16 → DRG; 10.21.0.0/16 → DRG | subnet `oci-net-hub-fw-subnet` |
| `oci-net-hub-drg-ingress-rt` | 0.0.0.0/0 → **Private IP** 10.100.0.10 | the hub's DRG attachment (3.6) |
| `oci-net-hub-nat-return-rt` | 10.20.0.0/16 → Private IP 10.100.0.10; 10.21.0.0/16 → Private IP 10.100.0.10 | NAT gateway `oci-net-hub-nat` (NAT gateway → Edit → Route table) |

**Fixed:** the source's single "hub route table 0/0 → DRG" is replaced by these three. Without the NAT return table, replies from the internet skip the inspection point.

## 3.4 Spokes [steps 18–19]

**Fixed (X1):** the CIDRs are new. The source's 10.0/16 and 10.1/16 are already used by the prod and non-prod VCNs on the same DRG.

| VCN | CIDR | Subnet | Route table | Security list |
|---|---|---|---|---|
| `oci-net-spoke-a` | 10.20.0.0/16 | `oci-net-spoke-a-app` 10.20.0.0/24, private | `oci-net-spoke-a-rt`: 0.0.0.0/0 → DRG | `oci-net-spoke-a-sl`: TCP 8080 + ICMP from 10.0.0.0/8 |
| `oci-net-spoke-b` | 10.21.0.0/16 | `oci-net-spoke-b-app` 10.21.0.0/24, private | `oci-net-spoke-b-rt`: 0.0.0.0/0 → DRG | `oci-net-spoke-b-sl`: same |

The spokes have no NAT, internet or service gateway. The DRG is their only exit.

## 3.5 DRG route tables [steps 20–21]

1. **DRG oci-net-shared-drg → DRG route tables → Create DRG route table**:
   - `oci-net-drg-rt-from-spokes`: static rule 0.0.0.0/0 → next hop **VCN attachment** `hub-attach`. Create the attachment first (3.6), then come back.
   - `oci-net-drg-rt-from-hub`: 10.20.0.0/16 → `spoke-a-attach`; 10.21.0.0/16 → `spoke-b-attach`.

## 3.6 Attachments

| Attachment | VCN | DRG route table | VCN route table (advanced) |
|---|---|---|---|
| `hub-attach` | oci-net-hub | `oci-net-drg-rt-from-hub` | `oci-net-hub-drg-ingress-rt` |
| `spoke-a-attach` | oci-net-spoke-a | `oci-net-drg-rt-from-spokes` | none |
| `spoke-b-attach` | oci-net-spoke-b | `oci-net-drg-rt-from-spokes` | none |

## 3.7 Prove it [step 23]

**Network Command Center → Path Analyzer → Create analysis**:

| Name | Source | Destination | Protocol | Expected |
|---|---|---|---|---|
| spoke-a to spoke-b tcp 8080 | IP 10.20.0.10 | IP 10.21.0.10 | TCP, dest port 8080 | Reachable, via `oci-net-hub-router` |
| spoke-a to internet tcp 443 | IP 10.20.0.10 | IP 8.8.8.8 | TCP, dest port 443 | Reachable, egress **NAT gateway** |

**Fixed (X3):** the source expects "via hub IGW". Spoke instances are private, so the exit is NAT.

Tick **bi-directional** for the first one. It should show the same router in both directions.
