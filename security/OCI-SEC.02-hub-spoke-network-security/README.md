# OCI-SEC.02 · Hub-and-spoke network security

AgbabuLLC's internet-facing web tier sits in a hub DMZ behind a WAF. Its app and database tiers sit in a spoke with no internet route of their own. Admins reach servers only through OCI Bastion, from one known IP.

## What you build

```
 Internet ─▶ WAF oci-sec-waf-policy (OWASP set: LFI, RCE, PHP, XSS, SQLi → 403; 1000 req/60 s/IP → 429 for 300 s)
              └─ oci-sec-dmz-lb (10 Mbps, HTTP :80)  →  oci-sec-web-endpoint 10.0.0.10:8080
 ┌── oci-sec-hub-vcn 10.0.0.0/16 ───────────────────────────────────────────────┐
 │ oci-sec-hub-dmz 10.0.0.0/24 (public)  rt: 0/0 → IGW · 10.1/16 → router       │
 │ oci-sec-hub-fw  10.0.1.0/24 (private) oci-sec-hub-router 10.0.1.10            │
 │                 rt: 0/0 → NAT · OSN → SGW · 10.1/16 → DRG                     │
 └──────────────────────────────┬────────────────────────────────────────────────┘
                       oci-sec-drg (hub ingress rt: 0/0, 10.0.0.0/24 → router)
 ┌── oci-sec-spoke-vcn 10.1.0.0/16 ─────────────┴────────────────────────────────┐
 │ oci-sec-spoke-app 10.1.0.0/24  oci-sec-app-endpoint 10.1.0.10  NSG app :8080 from DMZ │
 │ oci-sec-spoke-db  10.1.1.0/24  oci-sec-db-endpoint  10.1.1.10  NSG db :1521 from app NSG│
 │ ocisecbastion (standard) → SSH only from <your IP>/32, only to app/db NSGs    │
 └────────────────────────────────────────────────────────────────────────────────┘
```

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/security/OCI-SEC.02-hub-spoke-network-security/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: OCI Bastion as the only admin path](architecture/adr-001-bastion-only-admin.md) and [threat notes](architecture/threat-notes.md)

## Needs

- OCI-SEC.01 (compartment `oci-sec-network`).
- Your public IP for `bastion_client_cidr` (`curl -s https://checkip.amazonaws.com`).
- A1 budget: router + 3 endpoints = 4 OCPU, the whole Always Free allowance. Use `instance_shape = "VM.Standard.E5.Flex"` if other projects are already using A1.

## Cost

- WAF: billed per policy and per million requests, with a monthly free allowance. Check the current figures on [Oracle's price list](https://www.oracle.com/cloud/price-list/); they weren't confirmed for this README. A lab's few thousand test requests are negligible.
- Load balancer: 10 Mbps flexible is Always Free (one per tenancy).
- Bastion: free.
- Instances: Always Free A1.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # bastion_client_cidr = your IP/32
terraform init && terraform apply
terraform output waf_tests
```

## Prove it

| Test | Expected |
|---|---|
| `curl http://<lb>/health` | 200 |
| `curl "http://<lb>/?id=1' OR '1'='1"` | **403** `{"blocked": "oci-sec-waf"}` (SQLi) |
| `curl "http://<lb>/?q=<script>alert(1)</script>"` | 403 (XSS) |
| `curl "http://<lb>/?file=../../../../etc/passwd"` | 403 (LFI) |
| `for i in $(seq 1100); do curl -s -o /dev/null -w '%{http_code}\n' http://<lb>/health; done \| sort \| uniq -c` | a run of 429s after about 1000 requests |
| Bastion → Create session → Managed SSH → `oci-sec-app-endpoint` | shell on 10.1.0.10 |
| Same session request from another IP | rejected: the client CIDR doesn't match |
| Path Analyzer 10.0.0.10 → 10.1.0.10 TCP 8080 | Reachable via `oci-sec-hub-router` |

WAF logs: **WAF → Firewalls → oci-sec-waf-on-dmz-lb → Logs → Enable**. Each 403 shows the matching rule key.

## Switches

| Variable | Set by | Effect |
|---|---|---|
| `zpr_attributes = true` | OCI-SEC.08 | VCNs get `oci-sec-tiers.vcn`, and endpoints get `oci-sec-tiers.tier` (enforce) |

## Clean up

`terraform destroy`. Check that no Bastion sessions are left active first.

## Fixes from the source document

- **X2:** spoke traffic needs a private-IP next hop in the hub. The router VM at 10.0.1.10 is one.
- **X6/X9:** security lists carry ICMP only. The source left SSH from 0.0.0.0/0 on the default list, and lists and NSGs are a union. The fw subnet is the one exception, because the router has to accept forwarded traffic.
- **S6:** the app NSG uses the **DMZ CIDR** as its source. An NSG rule can't name an NSG in another VCN.
- **S7:** the Bastion allow-list is your **public** IP. The source's 10.0.0.0/8 would have blocked you. The variable rejects 0.0.0.0/0 and 10.x.
- **S8:** the WAF capability keys are right (9300000 is LFI, not "OWASP CRS v3.3"), versions come from Oracle's capability list, and the policy is **attached** to a load balancer this project builds.
- **S20:** the DMZ route table gets 10.1.0.0/16 → router. Without it, Path Analyzer fails on routing before ZPR (OCI-SEC.08) is ever tested.
