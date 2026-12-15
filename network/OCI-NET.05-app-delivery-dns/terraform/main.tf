variable "compartment_ocid" {
  type = string
}

variable "backend_ips" {
  type        = list(string)
  default     = ["10.0.1.10"] # the app endpoint from OCI-NET.04
  description = "App servers behind the L7 load balancer, port 8080 with /health."
}

variable "db_backend_ips" {
  type    = list(string)
  default = ["10.0.2.10"] # the db endpoint from OCI-NET.04 (listens on 1521)
}

variable "cipher_suite_name" {
  type        = string
  default     = "oci-tls-12-13-wider-ssl-cipher-suite-v1"
  description = "Fixed (review N10): a TLS 1.2 + 1.3 listener needs a suite with TLS 1.3 ciphers. List them with: oci lb ssl-cipher-suite list --load-balancer-id <id>."
}

variable "zpr_web_attribute" {
  type        = bool
  default     = false
  description = "Label the load balancer tier=web (needs OCI-NET.04 and zpr_vcn_value in OCI-NET.01)."
}

variable "public_zone_name" {
  type        = string
  default     = "example.com"
  description = "Use a domain you own if you want the DNSSEC chain to validate. example.com is reserved (RFC 2606)."
}

variable "www_ttl" {
  type        = number
  default     = 300
  description = "TTL for www (record or steering policy). OCI-NET.10 lowers it before cutover."
}

variable "www_override_ip" {
  type        = string
  default     = ""
  description = "OCI-NET.10: during the parallel run, point www at the on-prem public IP; empty = the OCI load balancer."
}

variable "enable_steering" {
  type        = bool
  default     = true
  description = "FAILOVER steering policy + HTTPS health check on www."
}

variable "secondary_answer_ip" {
  type        = string
  default     = "192.0.2.10" # TEST-NET-1 placeholder (the doc's 1.1.1.1 is a real third-party resolver)
  description = "DR region load balancer IP (OCI-NET.07)."
}

variable "forwarding_rules" {
  description = "Resolver forwarding rules (OCI-NET.08 fills this). The endpoint must already exist."
  type = list(object({
    domains              = list(string)
    target_ips           = list(string)
    source_endpoint_name = string
  }))
  default = []
}

locals {
  tags        = { Project = "oci-net-portfolio", Lab = "OCI-NET.05" }
  prod_vcn_id = one(data.oci_core_vcns.prod.virtual_networks[*].id)
  subnet      = { for s in data.oci_core_subnets.prod.subnets : trimprefix(s.display_name, "oci-net-prod-") => s.id }
  nsg         = { for n in data.oci_core_network_security_groups.prod.network_security_groups : trimprefix(n.display_name, "oci-net-prod-nsg-") => n.id }

  lb_public_ip = one([for i in oci_load_balancer_load_balancer.prod.ip_address_details : i.ip_address if i.is_public])
  nlb_ip       = one([for i in oci_network_load_balancer_network_load_balancer.db.ip_addresses : i.ip_address if i.ip_version == "IPV4"])
  www_ip       = var.www_override_ip != "" ? var.www_override_ip : local.lb_public_ip
}

data "oci_core_vcns" "prod" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-prod-vcn"
}

data "oci_core_subnets" "prod" {
  compartment_id = var.compartment_ocid
  vcn_id         = local.prod_vcn_id
}

data "oci_core_network_security_groups" "prod" {
  compartment_id = var.compartment_ocid
  vcn_id         = local.prod_vcn_id
}

# ======================= 5.1 Flexible Load Balancer (L7) =======================
resource "oci_load_balancer_load_balancer" "prod" {
  compartment_id             = var.compartment_ocid
  display_name               = "oci-net-prod-lb"
  shape                      = "flexible"
  is_private                 = false
  subnet_ids                 = [local.subnet["web"]]
  network_security_group_ids = [local.nsg["web"]] # so the app NSG's "from web NSG" rule admits it
  shape_details {
    minimum_bandwidth_in_mbps = 10
    maximum_bandwidth_in_mbps = 100
  }
  security_attributes = var.zpr_web_attribute ? {
    "oci-net-tiers.tier.value" = "web"
    "oci-net-tiers.tier.mode"  = "enforce"
  } : {}
  freeform_tags = local.tags
}

resource "oci_load_balancer_backend_set" "app" {
  load_balancer_id = oci_load_balancer_load_balancer.prod.id
  name             = "oci-net-backend-app"
  policy           = "ROUND_ROBIN"
  health_checker {
    protocol          = "HTTP"
    port              = 8080
    url_path          = "/health"
    return_code       = 200
    interval_ms       = 10000
    timeout_in_millis = 3000
    retries           = 3
  }
  lb_cookie_session_persistence_configuration {
    cookie_name      = "ORACLELBSESSION"
    disable_fallback = false
    is_http_only     = true
    is_secure        = true
  }
}

resource "oci_load_balancer_backend" "app" {
  for_each         = toset(var.backend_ips)
  load_balancer_id = oci_load_balancer_load_balancer.prod.id
  backendset_name  = oci_load_balancer_backend_set.app.name
  ip_address       = each.value
  port             = 8080
}

# Self-signed certificate for the lab. Its private key is in the Terraform state; use OCI
# Certificates (certificate_ids) for anything real.
resource "tls_private_key" "lb" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_self_signed_cert" "lb" {
  private_key_pem       = tls_private_key.lb.private_key_pem
  validity_period_hours = 720
  allowed_uses          = ["key_encipherment", "digital_signature", "server_auth"]
  dns_names             = ["www.${var.public_zone_name}"]
  subject {
    common_name  = "www.${var.public_zone_name}"
    organization = "Obattin Inc. (lab)"
  }
}

resource "oci_load_balancer_certificate" "lab" {
  load_balancer_id   = oci_load_balancer_load_balancer.prod.id
  certificate_name   = "oci-net-lab-cert"
  public_certificate = tls_self_signed_cert.lb.cert_pem
  private_key        = tls_private_key.lb.private_key_pem
  lifecycle {
    create_before_destroy = true
  }
}

resource "oci_load_balancer_listener" "https" {
  load_balancer_id         = oci_load_balancer_load_balancer.prod.id
  name                     = "oci-net-https-listener"
  default_backend_set_name = oci_load_balancer_backend_set.app.name
  port                     = 443
  protocol                 = "HTTP" # TLS ends at the LB; plain HTTP to the backends
  ssl_configuration {
    certificate_name        = oci_load_balancer_certificate.lab.certificate_name
    protocols               = ["TLSv1.2", "TLSv1.3"]
    cipher_suite_name       = var.cipher_suite_name
    server_order_preference = "ENABLED"
    verify_peer_certificate = false
  }
}

resource "oci_load_balancer_rule_set" "redirect" {
  load_balancer_id = oci_load_balancer_load_balancer.prod.id
  name             = "oci_net_https_redirect_rules" # rule set names allow letters, numbers and _
  items {
    action        = "REDIRECT"
    response_code = 301
    conditions {
      attribute_name  = "PATH"
      attribute_value = "/"
      operator        = "FORCE_LONGEST_PREFIX_MATCH"
    }
    redirect_uri {
      protocol = "HTTPS"
      port     = 443
      host     = "{host}"
      path     = "{path}"
      query    = "{query}"
    }
  }
}

resource "oci_load_balancer_listener" "http" {
  load_balancer_id         = oci_load_balancer_load_balancer.prod.id
  name                     = "oci-net-http-redirect"
  default_backend_set_name = oci_load_balancer_backend_set.app.name # required even for a redirect
  port                     = 80
  protocol                 = "HTTP"
  rule_set_names           = [oci_load_balancer_rule_set.redirect.name]
}

# ======================= 5.2 Network Load Balancer (L4) for Oracle DB =======================
resource "oci_network_load_balancer_network_load_balancer" "db" {
  compartment_id             = var.compartment_ocid
  display_name               = "oci-net-nlb-db"
  subnet_id                  = local.subnet["db"]
  is_private                 = true
  network_security_group_ids = [local.nsg["db"]]
  freeform_tags              = local.tags
}

# The NLB's health checks come from its own IPs in the db subnet. The db NSG only admits the
# app NSG, so it needs this one extra rule.
resource "oci_core_network_security_group_security_rule" "db_from_nlb" {
  network_security_group_id = local.nsg["db"]
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.2.0/24"
  description               = "NLB health checks (OCI-NET.05)"
  tcp_options {
    destination_port_range {
      min = 1521
      max = 1522
    }
  }
}

resource "oci_network_load_balancer_backend_set" "db" {
  network_load_balancer_id = oci_network_load_balancer_network_load_balancer.db.id
  name                     = "oci-net-db-backendset"
  policy                   = "FIVE_TUPLE" # keeps a client's TCP session on one backend
  is_preserve_source       = true         # Fixed (review N11): source preservation is a backend-set setting
  health_checker {
    protocol           = "TCP"
    port               = 1521
    interval_in_millis = 10000
    timeout_in_millis  = 3000
    retries            = 3
  }
}

resource "oci_network_load_balancer_backend" "db" {
  for_each                 = toset(var.db_backend_ips)
  network_load_balancer_id = oci_network_load_balancer_network_load_balancer.db.id
  backend_set_name         = oci_network_load_balancer_backend_set.db.name
  ip_address               = each.value
  port                     = 1521
}

resource "oci_network_load_balancer_listener" "db" {
  network_load_balancer_id = oci_network_load_balancer_network_load_balancer.db.id
  name                     = "oci-net-oracle-db-listener"
  default_backend_set_name = oci_network_load_balancer_backend_set.db.name
  port                     = 1521
  protocol                 = "TCP"
}

# ======================= 5.3 DNS =======================
# Fixed (review N12): private zones live in a private view, and the view is attached to the
# VCN's resolver.
resource "oci_dns_view" "private" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-private-view"
  scope          = "PRIVATE"
  freeform_tags  = local.tags
}

resource "oci_dns_zone" "internal" {
  compartment_id = var.compartment_ocid
  name           = "internal.example.com"
  zone_type      = "PRIMARY"
  scope          = "PRIVATE"
  view_id        = oci_dns_view.private.id
  freeform_tags  = local.tags
}

resource "oci_dns_rrset" "internal" {
  for_each = {
    app = var.backend_ips[0]
    db  = local.nlb_ip
  }
  zone_name_or_id = oci_dns_zone.internal.id
  domain          = "${each.key}.internal.example.com"
  rtype           = "A"
  scope           = "PRIVATE"
  view_id         = oci_dns_view.private.id
  items {
    domain = "${each.key}.internal.example.com"
    rtype  = "A"
    rdata  = each.value
    ttl    = 60
  }
}

data "oci_core_vcn_dns_resolver_association" "prod" {
  vcn_id = local.prod_vcn_id
}

resource "oci_dns_resolver" "prod" {
  resolver_id = data.oci_core_vcn_dns_resolver_association.prod.dns_resolver_id
  scope       = "PRIVATE"
  attached_views {
    view_id = oci_dns_view.private.id
  }
  dynamic "rules" {
    for_each = var.forwarding_rules
    content {
      action                 = "FORWARD"
      qname_cover_conditions = rules.value.domains
      destination_addresses  = rules.value.target_ips
      source_endpoint_name   = rules.value.source_endpoint_name
    }
  }
}

resource "oci_dns_zone" "public" {
  compartment_id = var.compartment_ocid
  name           = var.public_zone_name
  zone_type      = "PRIMARY"
  dnssec_state   = "ENABLED" # then publish the DS record at your registrar
  freeform_tags  = local.tags
}

# Plain www record when steering is off. With steering on, the policy answers for www.
resource "oci_dns_rrset" "www" {
  count           = var.enable_steering ? 0 : 1
  zone_name_or_id = oci_dns_zone.public.id
  domain          = "www.${var.public_zone_name}"
  rtype           = "A"
  items {
    domain = "www.${var.public_zone_name}"
    rtype  = "A"
    rdata  = local.www_ip
    ttl    = var.www_ttl
  }
}

resource "oci_health_checks_http_monitor" "www" {
  count               = var.enable_steering ? 1 : 0
  compartment_id      = var.compartment_ocid
  display_name        = "oci-net-www-health"
  targets             = [local.lb_public_ip]
  protocol            = "HTTPS"
  port                = 443
  path                = "/health"
  method              = "GET"
  interval_in_seconds = 30
  timeout_in_seconds  = 10
  freeform_tags       = local.tags
}

# Fixed (review N13): FAILOVER, not LOAD_BALANCE with weight 0.
resource "oci_dns_steering_policy" "www" {
  count                   = var.enable_steering ? 1 : 0
  compartment_id          = var.compartment_ocid
  display_name            = "oci-net-failover-steering"
  template                = "FAILOVER"
  ttl                     = var.www_ttl
  health_check_monitor_id = oci_health_checks_http_monitor.www[0].id
  answers {
    name  = "primary-region"
    rtype = "A"
    rdata = local.www_ip
    pool  = "primary"
  }
  answers {
    name  = "secondary-region"
    rtype = "A"
    rdata = var.secondary_answer_ip
    pool  = "secondary"
  }
  rules {
    rule_type = "FILTER"
    default_answer_data {
      answer_condition = "answer.isDisabled != true"
      should_keep      = true
    }
  }
  rules {
    rule_type = "HEALTH"
  }
  rules {
    rule_type = "PRIORITY"
    default_answer_data {
      answer_condition = "answer.pool == 'primary'"
      value            = 1
    }
    default_answer_data {
      answer_condition = "answer.pool == 'secondary'"
      value            = 99
    }
  }
  rules {
    rule_type     = "LIMIT"
    default_count = 1
  }
  freeform_tags = local.tags
}

resource "oci_dns_steering_policy_attachment" "www" {
  count              = var.enable_steering ? 1 : 0
  steering_policy_id = oci_dns_steering_policy.www[0].id
  zone_id            = oci_dns_zone.public.id
  domain_name        = "www.${var.public_zone_name}"
  display_name       = "www"
}

output "lb_public_ip" {
  value = local.lb_public_ip
}

output "nlb_private_ip" {
  value = local.nlb_ip
}

output "tests" {
  value = [
    "curl -I http://${local.lb_public_ip}             # expect 301 Location: https://...",
    "curl -k https://${local.lb_public_ip}/health      # expect 200 from 10.0.1.10",
    "openssl s_client -connect ${local.lb_public_ip}:443 -tls1_1 </dev/null   # expect handshake failure",
    "dig +short www.${var.public_zone_name} @<zone nameserver>",
  ]
}

output "dnssec_next_step" {
  value = "Console: DNS > Zones > ${var.public_zone_name} > DNSSEC: copy the DS record to your registrar (only works for a domain you own)."
}
