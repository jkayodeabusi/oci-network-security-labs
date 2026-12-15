# Address plan

The two portfolios are separate. Each has its own compartments, its own DRG and its own ranges. The security portfolio reuses 10.0/16 and 10.1/16 on **its own** DRG, so the two never overlap on one router. Don't connect the two DRGs.

## Network portfolio: DRG `oci-net-shared-drg` (primary region)
| Range | What | Project |
|---|---|---|
| 10.0.0.0/16 | `oci-net-prod-vcn`: web 10.0.0.0/24 (public), app 10.0.1.0/24, db 10.0.2.0/24 | OCI-NET.01 |
| 10.1.0.0/16 | `oci-net-nonprod-vcn`: app 10.1.1.0/24, db 10.1.2.0/24 | OCI-NET.01 |
| 10.20.0.0/16 | `oci-net-spoke-a`: app 10.20.0.0/24 (**changed** from 10.0/16, see review X1) | OCI-NET.03 |
| 10.21.0.0/16 | `oci-net-spoke-b`: app 10.21.0.0/24 (**changed** from 10.1/16) | OCI-NET.03 |
| 10.100.0.0/16 | `oci-net-hub`: fw 10.100.0.0/24, shared 10.100.1.0/24 | OCI-NET.03 |
| 10.100.0.10 | hub forwarding VM (default next hop) | OCI-NET.03 |
| 10.100.0.20 | OCI Network Firewall (next hop once deployed) | OCI-NET.04 |
| 10.0.1.53 | DNS forwarding endpoint | OCI-NET.08 |
| 10.10.0.0/30, 10.10.0.4/30 | IPSec tunnel BGP peering (inside the tunnels only) | OCI-NET.02 |
| 172.16.0.0/30 | FastConnect BGP peering (optional) | OCI-NET.02 |
| 192.168.0.0/16 | on-premises (simulated; `192.168.50.0/24` is the migration source range in OCI-NET.10) | OCI-NET.02, .10 |
| 10.200.0.0/16 | `oci-net-dr-hub` in the DR region: fw 10.200.0.0/24 | OCI-NET.07 |

## Security portfolio: DRG `oci-sec-drg`
| Range | What | Project |
|---|---|---|
| 10.0.0.0/16 | `oci-sec-hub-vcn`: dmz 10.0.0.0/24 (public), fw 10.0.1.0/24 | OCI-SEC.02 |
| 10.0.1.10 | hub forwarding VM (next hop for spoke traffic) | OCI-SEC.02 |
| 10.1.0.0/16 | `oci-sec-spoke-vcn`: app 10.1.0.0/24, db 10.1.1.0/24 | OCI-SEC.02 |
| 10.0.0.10 / 10.1.0.10 / 10.1.1.10 | ZPR test endpoints web / app / db | OCI-SEC.08 |
