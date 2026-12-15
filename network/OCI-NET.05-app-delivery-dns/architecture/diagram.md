# OCI-NET.05 · Application delivery and DNS: architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-prod-vcn · 10.0.0.0/16"]
      subgraph g2["web 10.0.0.0/24"]
        lb["oci-net-prod-lb<br/>flex 10–100 Mbps"]
        cert["TLS certificate<br/>self-signed in the lab"]
      end
      subgraph g3["app 10.0.1.0/24"]
        app["App backend<br/>10.0.1.10:8080 · LB cookie"]
      end
      subgraph g4["db 10.0.2.0/24"]
        nlb["oci-net-nlb-db<br/>1521 · source IP kept"]
        db["db endpoint<br/>10.0.2.10:1521"]
      end
      resolver["VCN resolver"]
      view["Private view<br/>internal.example.com"]
    end
    pub["Public zone<br/>DNSSEC on"]
    steer["www steering<br/>FAILOVER"]
    health["Health check<br/>HTTP /health"]
  end
  user(("Customers"))
  dr(("Secondary answer<br/>192.0.2.10 placeholder"))
  user -- "resolve www" --> steer
  steer -- "www record" --> pub
  health -. "probe" .-> lb
  steer -. "failover answer" .-> dr
  user -- "HTTPS 443 (80 → 301)" --> lb
  lb --> cert
  lb -- "8080" --> app
  app -- "1521" --> nlb
  nlb --> db
  app -. "db.internal…?" .-> resolver
  resolver --> view
  user -. "✗ NXDOMAIN from the internet" .-> view
```

## Trust boundaries

1. **Internet → LB:** TLS 1.2/1.3; :80 redirects only.
2. **App → DB:** through the NLB, source IP preserved; NSG db is the gate.
3. **DNS:** internal.example.com exists only in a private view.

## Optional and paid parts (switches default off)

- `zpr_web_attribute`: label the LB when ZPR is on.
- `secondary_answer_ip`: a real DR address.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.05-app-delivery-dns/architecture/solution-report.html).
