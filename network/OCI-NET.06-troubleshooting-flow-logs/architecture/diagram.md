# OCI-NET.06 · Troubleshooting with flow logs and Path Analyzer: architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-prod-vcn · 10.0.0.0/16"]
      subgraph g2["web 10.0.0.0/24"]
        web["web 10.0.0.10<br/>NSG web"]
        flw["flow log web<br/>ACCEPT + REJECT"]
      end
      subgraph g3["app 10.0.1.0/24"]
        app["app 10.0.1.10<br/>NSG app"]
        fla["flow log app<br/>ACCEPT + REJECT"]
      end
      subgraph g4["db 10.0.2.0/24"]
        db["db 10.0.2.10<br/>NSG db"]
        fld["flow log db<br/>ACCEPT + REJECT"]
      end
    end
    lg["oci-net-flow-logs<br/>log group"]
    search["Logging search<br/>data.action = 'REJECT'"]
    la["Logging Analytics<br/>optional · paid"]
    pa["Path Analyzer<br/>5 saved tests"]
    nat["NAT gateway<br/>test 4"]
  end
  internet(("8.8.8.8<br/>test target"))
  web -- "1 · 8080 ✓" --> app
  app -- "2 · 1521 ✓" --> db
  web -. "3 · ✗ db NSG" .-> db
  app -- "4 · via NAT ✓" --> nat
  nat --> internet
  db -. "5 · ✗ no route" .-> internet
  fla --> lg
  flw --> lg
  fld --> lg
  lg --> search
  lg -. "connector (optional)" .-> la
  pa -. "runs tests 1–5" .-> app
```

## Trust boundaries

1. This project adds evidence, not controls: the boundaries are OCI-NET.01's.

## Optional and paid parts (switches default off)

- `enable_logging_analytics`: onboarding, LA log group and connector.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.06-troubleshooting-flow-logs/architecture/solution-report.html).
