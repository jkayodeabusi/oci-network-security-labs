# OCI-NET.05 · Application delivery and DNS

AgbabuLLC's customer portal needs HTTPS only, TLS 1.2+ and sticky sessions. Its Oracle database needs a stable private address that keeps client IPs. The company also wants internal names that never leak to the internet, and a public name that fails over to the DR region.

## What you build

```
 Internet ─ :80 ─▶ oci-net-prod-lb (flexible 10–100 Mbps, web subnet, NSG web)
                    ├─ listener oci-net-http-redirect :80  → 301 https://{host}{path}?{query}
                    └─ listener oci-net-https-listener :443 TLS 1.2/1.3 (oci-tls-12-13-wider-ssl-cipher-suite-v1)
                         └─ backend set oci-net-backend-app  round robin · /health :8080 · LB cookie
                              └─ 10.0.1.10:8080 (OCI-NET.04 app endpoint)

 app tier ─▶ oci-net-nlb-db (private, db subnet) :1521  five-tuple · source IP preserved
                 └─ 10.0.2.10:1521

 DNS  private view oci-net-private-view (attached to the prod VCN resolver)
        zone internal.example.com:  app → 10.0.1.10 · db → NLB IP
      public zone <your domain> (DNSSEC on)
        www → FAILOVER steering (primary LB IP, health-checked; secondary 192.0.2.10 placeholder)
```

## Architecture

- [Interactive report](https://jkayodeabusi.github.io/oci-network-security-labs/network/OCI-NET.05-app-delivery-dns/architecture/solution-report.html): drawing, paths, phases and a step-by-step journey
- [Solution report](architecture/solution-report.md) and [diagram](architecture/diagram.md) (Markdown + Mermaid)
- [ADR-001: A private NLB with source IP preservation in front of the database](architecture/adr-001-nlb-preserve-source.md) and [threat notes](architecture/threat-notes.md)

## Needs

- OCI-NET.01. The backends are OCI-NET.04's endpoints, so deploy .04 first or change `backend_ips` and `db_backend_ips`.
- A domain you own, if you want DNSSEC to validate end to end. `example.com` is reserved (RFC 2606) and works only as a placeholder (review N14).
- If ZPR is on (OCI-NET.04): set `zpr_web_attribute = true`. Otherwise the unlabelled load balancer can't reach the `tier:app` backend. OCI-NET.04 already allows the NLB (db subnet) to reach the db endpoint.

## Cost

- Load balancer: the first flexible LB at 10 Mbps is in Always Free. This one is min 10 and max 100, and bandwidth above 10 Mbps is billed per Mbps-hour when used.
- NLB: no charge.
- DNS: public zones and queries are billed per zone-month and per million queries (small).
- Health checks: billed per monitor-month after the free allowance.
- Steering policies: billed per million DNS queries.

Check [Oracle's price list](https://www.oracle.com/cloud/price-list/) for current rates.

## Deploy

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars   # public_zone_name
terraform init && terraform apply
terraform output tests
```

DNSSEC: **DNS → Zones → your zone → DNSSEC**. Copy the **DS record** to your registrar. Only an owned domain can do this.

## Prove it

```bash
curl -I http://<lb_public_ip>                    # 301, Location: https://...
curl -k https://<lb_public_ip>/health             # 200 "... ok /health"
openssl s_client -connect <lb_public_ip>:443 -tls1_1 </dev/null    # handshake failure
openssl s_client -connect <lb_public_ip>:443 -tls1_3 </dev/null    # TLSv1.3 negotiated
```

- From an instance in the prod VCN: `dig +short db.internal.example.com` returns the NLB IP.
- From your laptop: `dig db.internal.example.com` returns NXDOMAIN. The private names don't leak.
- Steering: stop the app backend. Within a few health-check intervals, `dig www.<zone> @<zone nameserver>` answers `192.0.2.10`.

## Clean up

`terraform destroy`. The LB certificate's private key lives in the state (self-signed, lab only). For anything real, use OCI Certificates.

## Fixes from the source document

- **N10:** the TLS 1.2 + 1.3 listener uses a cipher suite with TLS 1.3 ciphers.
- **N11:** source-IP preservation is set on the NLB backend set (`is_preserve_source`). The "licensing audit" claim was removed.
- **N12:** the private zone lives in a private view attached to the VCN resolver, not "select VCN".
- **N13:** steering uses the **FAILOVER** template. The source's LOAD_BALANCE with weight 0 never fails over. The placeholder secondary is TEST-NET `192.0.2.10`, not the real resolver `1.1.1.1`.
- **N14:** the public zone name is a variable.
