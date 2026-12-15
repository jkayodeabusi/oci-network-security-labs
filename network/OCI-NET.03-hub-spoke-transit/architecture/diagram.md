# OCI-NET.03 · Hub-and-spoke with transit routing: architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-spoke-a · 10.20.0.0/16"]
      a["spoke-a-test<br/>10.20.0.10 · 0/0 → DRG"]
    end
    subgraph g2["oci-net-spoke-b · 10.21.0.0/16"]
      b["spoke-b-test<br/>10.21.0.10:8080"]
    end
    subgraph g3["oci-net-hub · 10.100.0.0/16"]
      subgraph g4["fw subnet 10.100.0.0/24"]
        router["oci-net-hub-router<br/>10.100.0.10 · skip src/dst"]
        fwrt["fw-rt<br/>0/0 → NAT · spokes → DRG"]
      end
      ingress["hub ingress rt<br/>0/0 → 10.100.0.10"]
      nat["oci-net-hub-nat"]
      sgw["Service gateway"]
      natrt["NAT return rt<br/>spokes → 10.100.0.10"]
    end
    pa["Path Analyzer<br/>2 saved tests"]
    drg["oci-net-shared-drg"]
    rts["DRG rt from-spokes<br/>0/0 → hub-attach"]
    rth["DRG rt from-hub<br/>10.20/16, 10.21/16 → spokes"]
  end
  internet(("Internet"))
  a -- "0/0" --> drg
  drg --> rts
  drg -- "hub-attach" --> ingress
  ingress -- "→ 10.100.0.10" --> router
  router -- "spokes → DRG" --> drg
  drg --> rth
  drg -- "from-hub table" --> b
  router --> fwrt
  router -- "0/0" --> nat
  nat --> internet
  nat -. "replies" .-> natrt
  router -- "OSN" --> sgw
  a -. "✗ no direct route" .-> b
  pa -. "saved tests" .-> drg
```

## Trust boundaries

1. **Spoke → anywhere:** a spoke's only route is 0/0 → DRG, and the DRG sends it to the hub.
2. **Hub entry:** the hub attachment's ingress route table hands every packet to the next hop's private IP.
3. **Hub exit:** fw-rt and the NAT return table route back through the same private IP.

## Optional and paid parts (switches default off)

- `enable_test_instances`: two A1 test instances.
- `next_hop_ip` / `deploy_router_vm`: switch to the OCI-NET.04 firewall.
- `extra_hub_to_drg_cidrs`: add the DR hub range after OCI-NET.07.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.03-hub-spoke-transit/architecture/solution-report.html).
