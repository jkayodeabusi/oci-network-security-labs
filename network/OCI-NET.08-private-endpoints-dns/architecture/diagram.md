# OCI-NET.08 · Private endpoints and hybrid DNS: architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-prod-vcn · 10.0.0.0/16"]
      subgraph g2["app 10.0.1.0/24"]
        app["App server"]
        pe["Object Storage PE<br/>ocinetpe-… private name"]
        nsgep["NSG endpoints<br/>443 + 53 from 10.0/16"]
        fwd["Resolver endpoint<br/>forwarder 10.0.1.53"]
      end
      subgraph g3["db 10.0.2.0/24"]
        adb["oci-net-adb<br/>private only · ⚠ paid, off"]
        nsgdb["NSG db"]
      end
      resolver["VCN resolver"]
      view["Private view<br/>adb.internal.example.com"]
      rule["Forwarding rule<br/>corp.example.local → on-prem"]
    end
    os["Object Storage<br/>bucket"]
    drg["DRG + VPN<br/>OCI-NET.02"]
  end
  subgraph g4["On-premises"]
    ondns["On-prem DNS<br/>192.168.1.53"]
  end
  app -- "443 private" --> pe
  pe -- "private endpoint" --> os
  nsgep --> pe
  app -- "1521 (private)" --> adb
  nsgdb --> adb
  app -- "DNS query" --> resolver
  resolver --> view
  resolver --> rule
  rule --> fwd
  fwd -- "53" --> drg
  drg -- "VPN" --> ondns
```

## Trust boundaries

1. **VCN → Object Storage:** through the private endpoint's IP, guarded by NSG endpoints.
2. **VCN → ADB:** private endpoint only, NSG db.
3. **DNS → on-prem:** only names matching the forwarding rule, over the VPN.

## Optional and paid parts (switches default off)

- `enable_private_adb` (⚠ ECPU-hour billing).

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.08-private-endpoints-dns/architecture/solution-report.html).
