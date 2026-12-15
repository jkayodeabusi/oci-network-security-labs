# OCI-NET.10 · Data-centre migration and DNS cutover: architecture

```mermaid
flowchart LR
  subgraph g0["On-premises data centre"]
    onapp["Portal (on-prem)<br/>today's www"]
    onsync["Data sync source<br/>192.168.50.0/24"]
    cpe["oci-net-migration-cpe<br/>Temporary=true"]
  end
  subgraph g1["Region · uk-london-1 (OCI)"]
    dns["www (OCI-NET.05)<br/>www_ttl 300 → 60"]
    lb["oci-net-prod-lb"]
    app["App tier<br/>OCI-NET.04 endpoints"]
    gates["Gate alarms<br/>backends · 5xx · p95 · tunnel"]
    check["cutover-check.sh<br/>GO / NO-GO"]
    ons["oci-net-alerts"]
    vpn["oci-net-migration-vpn<br/>static · RemoveAfter"]
    drg["oci-net-shared-drg"]
    resq["Resource query<br/>freeformTags.Temporary"]
  end
  users(("Customers"))
  users -- "resolve www" --> dns
  dns -. "T-1: www → on-prem" .-> onapp
  dns -- "T-0: www → LB" --> lb
  lb --> app
  onsync --> cpe
  cpe -- "IPSec (sync + parallel run)" --> vpn
  vpn --> drg
  drg -- "parallel run" --> app
  lb -- "metrics" --> gates
  vpn -. "TunnelState" .-> gates
  gates --> check
  gates -- "FIRING" --> ons
  check -. "NO-GO → www back to on-prem" .-> dns
  resq -. "find leftovers" .-> vpn
```

## Trust boundaries

1. **On-prem → OCI during migration:** only the temporary tunnel, static routes 192.168.50.0/24.

## Optional and paid parts (switches default off)

- `enable_migration_vpn`: the temporary tunnel (no hourly charge; remove by RemoveAfter).

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.10-migration-cutover/architecture/solution-report.html).
