# OCI-NET.07 · Multi-region disaster recovery network: architecture

```mermaid
flowchart LR
  subgraph g0["uk-london-1 (primary)"]
    sa["spoke-a<br/>10.20.0.0/16"]
    pa["Path Analyzer<br/>spoke-a → DR hub"]
    sb["spoke-b<br/>10.21.0.0/16"]
    fromhub["DRG rt from-hub<br/>+ 10.200/16 → RPC"]
    drg["oci-net-shared-drg"]
    hub["Hub next hop<br/>router or firewall"]
    rpcp["oci-net-rpc-primary"]
    fromrpc["DRG rt from-rpc<br/>spokes → hub-attach"]
  end
  subgraph g1["eu-frankfurt-1 (DR)"]
    subgraph g2["oci-net-dr-hub · 10.200.0.0/16"]
      drfw["DR fw subnet<br/>10.200.0.0/24"]
      drnat["DR NAT"]
      drsgw["DR service gw"]
    end
    rpcd["oci-net-rpc-dr"]
    drdrg["oci-net-dr-drg"]
    drrt["dr-drg-rt<br/>10/8 → RPC"]
  end
  sa -- "10.200/16 → hub" --> drg
  drg -- "inspect first" --> hub
  hub -- "→ RPC" --> rpcp
  drg --> fromhub
  rpcp -- "Oracle backbone" --> rpcd
  rpcd --> drdrg
  drdrg -- "10.200.0.0/24" --> drfw
  drdrg --> drrt
  rpcp -- "return via hub" --> fromrpc
  drfw --> drnat
  sa -. "✗ no bypass of the hub" .-> rpcp
  pa -. "hops include the hub" .-> hub
```

## Trust boundaries

1. **Primary ↔ DR:** only through the RPC pair, over Oracle's backbone.
2. **DR → spokes:** from-rpc table sends everything to the hub first.

## Optional and paid parts (switches default off)

- Needs a paid account with the DR region subscribed.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.07-multi-region-dr/architecture/solution-report.html).
