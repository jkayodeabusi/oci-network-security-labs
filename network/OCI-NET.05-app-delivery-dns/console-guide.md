# OCI-NET.05 · Console click-through

Source step numbers are in brackets. **Fixed:** marks a change from the source document.

## 5.1 Load balancer [steps 32–35]

1. **Networking → Load balancers → Create load balancer → Load balancer**.
   - Name `oci-net-prod-lb`, visibility **Public**, ephemeral IP.
   - Shape **Flexible**: minimum 10 Mbps, maximum 100 Mbps.
   - VCN `oci-net-prod-vcn`, subnet `oci-net-prod-web`, **Use network security groups** → `oci-net-prod-nsg-web`.

   The NSG matters: the app NSG admits 8080 only *from the web NSG*. Without it, the health checks fail.
2. **Backends**: policy **Weighted round robin**. Add backend IP `10.0.1.10`, port `8080`.
   - Health check: HTTP, port 8080, URL path `/health`, status 200, interval 10000 ms, timeout 3000 ms, retries 3.
   - Session persistence: **Enable load balancer cookie persistence**, cookie `ORACLELBSESSION`, Secure and HTTP-only ticked.
   - Backend set name `oci-net-backend-app`.
3. **Listener**: name `oci-net-https-listener`, HTTPS, port 443.
   - Certificate: upload a certificate. For a lab, generate a self-signed one with:
     `openssl req -x509 -newkey rsa:2048 -nodes -days 30 -keyout key.pem -out cert.pem -subj "/CN=www.<zone>"`
   - **Fixed (N10):** cipher suite `oci-tls-12-13-wider-ssl-cipher-suite-v1`, protocols TLS 1.2 and TLS 1.3. The source's `oci-wider-compatible-ssl-cipher-suite-v1` has no TLS 1.3 ciphers.
4. Create. Then **Rule sets → Create rule set** `oci_net_https_redirect_rules`:
   - URL redirect rule, condition **Path** force-longest-prefix-match `/`.
   - Redirect to protocol HTTPS, port 443, host `{host}`, path `{path}`, query `{query}`, response **301**.
5. **Listeners → Create listener** `oci-net-http-redirect`: HTTP, port 80, backend set `oci-net-backend-app`, rule set `oci_net_https_redirect_rules`.

## 5.2 Network load balancer [step 36]

1. **Create load balancer → Network load balancer**.
   - Name `oci-net-nlb-db`, visibility **Private**, subnet `oci-net-prod-db`, NSG `oci-net-prod-nsg-db`.
2. Listener `oci-net-oracle-db-listener`: TCP, port 1521.
3. Backend set `oci-net-db-backendset`:
   - Policy **5-tuple hash**.
   - **Fixed (N11):** tick **Preserve source IP** on the backend set. The NLB-level "transparent" flag is something else.
   - Health check TCP 1521.
4. Backend `10.0.2.10:1521`.
5. In `oci-net-prod-nsg-db`, add ingress TCP 1521–1522 from CIDR `10.0.2.0/24`. The NLB health-checks from its own IPs in the db subnet, and the NSG otherwise admits only the app NSG.

## 5.3 Private DNS [step 37]

**Fixed (N12):** private zones belong to a **private view**, and the view is attached to the VCN's resolver.

1. **Networking → DNS management → Private views → Create**: `oci-net-private-view`.
2. In the view → **Create zone**: `internal.example.com`, primary.
3. Records (A, TTL 60):
   - `app.internal.example.com` → 10.0.1.10
   - `db.internal.example.com` → the NLB's private IP
   Then **Publish changes**.
4. **Networking → VCNs → oci-net-prod-vcn → DNS resolver → Associated private views → Manage** → add `oci-net-private-view`.

## 5.4 Public DNS and DNSSEC [steps 38–39]

1. **DNS management → Zones → Create zone**: your domain (**Fixed (N14):** example.com is reserved), primary.
2. **DNSSEC → Enable**. Copy the DS record to your registrar.

## 5.5 Failover steering [step 40]

**Fixed (N13):** template **Failover**, not Load balancer with weight 0.

1. **Monitoring → Health checks → Create**, or create it inside the steering policy wizard. Name `oci-net-www-health`, HTTPS, port 443, path `/health`, target = the LB public IP, interval 30 s.
2. **DNS management → Traffic management steering policies → Create** → **Failover**.
   - Name `oci-net-failover-steering`, TTL `300`.
   - Answer pool `primary`: A record = LB public IP. Answer pool `secondary`: A `192.0.2.10` (placeholder until OCI-NET.07 has a DR load balancer).
   - Pool priority: primary first. Health check `oci-net-www-health`.
   - Attached domain: `www.<your zone>`.

## 5.6 Check

Run the four commands in the README's *Prove it* table, and the two `dig` checks.
