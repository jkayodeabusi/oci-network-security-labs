# OCI-SEC.02 · Hub-and-spoke network security: architecture

```mermaid
flowchart LR
  subgraph g0["oci-sec-hub-vcn · 10.0.0.0/16"]
    subgraph g1["dmz 10.0.0.0/24 (public)"]
      waf["oci-sec-waf-policy<br/>OWASP set · rate limit"]
      lb["oci-sec-dmz-lb<br/>10 Mbps · HTTP :80"]
      web["oci-sec-web-endpoint<br/>10.0.0.10:8080 · NSG web"]
    end
    subgraph g2["fw 10.0.1.0/24 (private)"]
      router["oci-sec-hub-router<br/>10.0.1.10 · skip src/dst"]
    end
  end
  subgraph g3["oci-sec-spoke-vcn · 10.1.0.0/16"]
    subgraph g4["app 10.1.0.0/24"]
      app["oci-sec-app-endpoint<br/>10.1.0.10 · NSG app :8080 from DMZ"]
      bastion["ocisecbastion<br/>standard · SSH only"]
    end
    subgraph g5["db 10.1.1.0/24"]
      db["oci-sec-db-endpoint<br/>10.1.1.10 · NSG db :1521 from app NSG"]
    end
  end
  internet(("Customers"))
  attacker["Attacker<br/>SQLi, XSS, LFI, flood"]
  admin["Admin laptop<br/>bastion_client_cidr /32"]
  drg["oci-sec-drg<br/>hub ingress rt → router"]
  spokert["spoke rt<br/>0/0 → DRG"]
  nat["Hub NAT + SGW<br/>spoke egress via router"]
  internet -- "HTTP" --> waf
  attacker -. "403 / 429" .-> waf
  waf --> lb
  lb -- "8080" --> web
  web -- "10.1/16 → router" --> router
  router -- "→ DRG" --> drg
  drg -- "8080" --> app
  app -- "1521 (app NSG)" --> db
  web -. "✗ no rule: web → db" .-> db
  admin -- "SSH from /32" --> bastion
  bastion -- "managed SSH" --> app
  bastion --> db
  router -- "0/0 → NAT" --> nat
  spokert -- "0/0" --> drg
```

## Trust boundaries

1. **Internet → DMZ:** WAF then LB; nothing else is public.
2. **Hub → spoke:** through the router and the DRG; NSGs gate each tier.
3. **Admin → servers:** Bastion only, from one /32.

## Optional and paid parts (switches default off)

- `enable_waf`, `enable_test_instances`.
- `zpr_attributes` (OCI-SEC.08).

Interactive version: [solution-report.html](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.02-hub-spoke-network-security/architecture/solution-report.html).
