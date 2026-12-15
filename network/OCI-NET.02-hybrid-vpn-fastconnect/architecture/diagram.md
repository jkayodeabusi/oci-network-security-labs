# OCI-NET.02 · Hybrid connectivity: Site-to-Site VPN and FastConnect: architecture

```mermaid
flowchart LR
  subgraph g0["On-premises · 192.168.0.0/16"]
    apps["On-prem apps<br/>ERP, staff"]
    cpe["CPE device<br/>ASN 65000 · public IP"]
    partner["FastConnect<br/>partner<br/>carrier circuit"]
  end
  subgraph g1["Region · uk-london-1 (OCI)"]
    subgraph g2["oci-net-prod-vcn · 10.0.0.0/16"]
      app["App tier<br/>NSG app: 8080 from on-prem"]
      rt["private-rt<br/>192.168/16 → DRG"]
    end
    ipsec["oci-net-ipsec-vpn<br/>2 tunnels · IKEv2 · BGP"]
    fc["FastConnect VC<br/>enable_fastconnect (off)"]
    psk["Shared secrets<br/>in Terraform state"]
    drg["oci-net-shared-drg"]
    drgrt["isolated-vcns table<br/>imports IPSec + VC routes"]
    mon["TunnelState metric<br/>alarm in OCI-NET.09"]
  end
  apps -- "to 10.0.0.0/16" --> cpe
  cpe -- "tunnel 1 + tunnel 2 (BGP)" --> ipsec
  ipsec --> drg
  drg -- "8080" --> app
  rt -- "return" --> drg
  drg -- "BGP prefixes" --> drgrt
  ipsec -. "PSKs" .-> psk
  partner -. "private circuit (optional)" .-> fc
  fc -.-> drg
  ipsec -. "TunnelState" .-> mon
```

## Trust boundaries

1. **Internet → tunnels:** IKEv2 with pre-shared keys; the keys live only in OCI and the Terraform state.
2. **On-prem → VCN:** the DRG table imports on-prem prefixes; NSG app is the only NSG that admits onprem_cidr, on 8080.

## Optional and paid parts (switches default off)

- `enable_fastconnect`: partner private virtual circuit (port-hour billing; needs a carrier).

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.02-hybrid-vpn-fastconnect/architecture/solution-report.html).
