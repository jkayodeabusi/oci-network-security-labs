# OCI-NET.09 · Network observability: architecture

```mermaid
flowchart LR
  subgraph g0["Region · uk-london-1 (OCI)"]
    subgraph g1["oci-net-hub · fw subnet"]
      hubfl["hub fw subnet flow log<br/>all transit crosses here"]
    end
    vpn["oci-net-ipsec-vpn<br/>TunnelState"]
    lb["oci-net-prod-lb<br/>backends, 5xx"]
    nlb["oci-net-nlb-db<br/>backends"]
    mon["Monitoring<br/>oci_vpn · oci_lbaas · oci_nlb"]
    alarms["4 alarms<br/>trigger delay 5 min"]
    ons["oci-net-alerts<br/>email subscription"]
    noc["NOC on-call"]
    lg["oci-net-flow-logs<br/>from OCI-NET.06"]
    sch["Connector<br/>optional"]
    la["Logging Analytics<br/>optional · paid"]
    script["run-path-tests.sh<br/>daily from cron / CI"]
    pa["Path Analyzer<br/>saved tests"]
    viz["Network visualizer<br/>topology"]
  end
  vpn --> mon
  lb -- "metrics" --> mon
  nlb --> mon
  mon --> alarms
  alarms -- "FIRING" --> ons
  ons -- "email" --> noc
  hubfl --> lg
  lg -.-> sch
  sch -.-> la
  script -- "re-run, read verdict" --> pa
```

## Trust boundaries

1. This project adds detection; the controls are OCI-NET.01–05's.

## Optional and paid parts (switches default off)

- `enable_logging_analytics`: connector + LA log group.

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.09-observability/architecture/solution-report.html).
