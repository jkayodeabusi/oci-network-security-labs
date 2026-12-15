variable "compartment_ocid" {
  type = string
}

variable "onprem_dns_ips" {
  type    = list(string)
  default = ["192.168.1.53"]
}

variable "onprem_domain" {
  type    = string
  default = "corp.example.local"
}

variable "forwarder_ip" {
  type    = string
  default = "10.0.1.53"
}

# Fixed (review N20): Always Free ADB can't use a private endpoint, so this builds its own
# paid ADB. ⚠️ 2 ECPU minimum, billed per ECPU-hour plus storage: destroy it the same day.
variable "enable_private_adb" {
  type    = bool
  default = false
}

locals {
  tags        = { Project = "oci-net-portfolio", Lab = "OCI-NET.08" }
  prod_vcn_id = one(data.oci_core_vcns.prod.virtual_networks[*].id)
  subnet      = { for s in data.oci_core_subnets.prod.subnets : trimprefix(s.display_name, "oci-net-prod-") => s.id }
  nsg         = { for n in data.oci_core_network_security_groups.prod.network_security_groups : trimprefix(n.display_name, "oci-net-prod-nsg-") => n.id }
  ns          = data.oci_objectstorage_namespace.this.namespace
  view_id     = one(data.oci_dns_views.private.views[*].id)
  zone_id     = one(data.oci_dns_zones.internal.zones[*].id)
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

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

# Built by OCI-NET.05.
data "oci_dns_views" "private" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-private-view"
  scope          = "PRIVATE"
}

data "oci_dns_zones" "internal" {
  compartment_id = var.compartment_ocid
  name           = "internal.example.com"
  scope          = "PRIVATE"
  view_id        = local.view_id
}

# ---------- NSG for the endpoints: HTTPS / SQL*Net / DNS from inside the VCN ----------
resource "oci_core_network_security_group" "pe" {
  compartment_id = var.compartment_ocid
  vcn_id         = local.prod_vcn_id
  display_name   = "oci-net-prod-nsg-endpoints"
  freeform_tags  = local.tags
}

resource "oci_core_network_security_group_security_rule" "pe_in" {
  for_each = {
    https = { proto = "6", min = 443, max = 443 }
    dns   = { proto = "17", min = 53, max = 53 }
  }
  network_security_group_id = oci_core_network_security_group.pe.id
  direction                 = "INGRESS"
  protocol                  = each.value.proto
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.0.0/16"
  dynamic "tcp_options" {
    for_each = each.value.proto == "6" ? [1] : []
    content {
      destination_port_range {
        min = each.value.min
        max = each.value.max
      }
    }
  }
  dynamic "udp_options" {
    for_each = each.value.proto == "17" ? [1] : []
    content {
      destination_port_range {
        min = each.value.min
        max = each.value.max
      }
    }
  }
}

resource "oci_core_network_security_group_security_rule" "pe_out" {
  network_security_group_id = oci_core_network_security_group.pe.id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination_type          = "CIDR_BLOCK"
  destination               = "0.0.0.0/0"
}

# ======================= 8.1 Object Storage private endpoint =======================
# Fixed (review N19): don't override objectstorage.<region>.oraclecloud.com. The endpoint gets
# its own FQDN, which OCI resolves to the private IP inside this VCN.
resource "oci_objectstorage_private_endpoint" "this" {
  compartment_id = var.compartment_ocid
  name           = "oci-net-objstore-pe"
  namespace      = local.ns
  subnet_id      = local.subnet["app"]
  prefix         = "ocinetpe"
  nsg_ids        = [oci_core_network_security_group.pe.id]
  access_targets {
    namespace      = local.ns
    compartment_id = "*"
    bucket         = "*"
  }
  freeform_tags = local.tags
}

# ======================= 8.2 Autonomous Database, private endpoint only =======================
resource "random_password" "adb" {
  count            = var.enable_private_adb ? 1 : 0
  length           = 24
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
  override_special = "#_-"
}

resource "oci_database_autonomous_database" "private" {
  count                       = var.enable_private_adb ? 1 : 0
  compartment_id              = var.compartment_ocid
  display_name                = "oci-net-adb"
  db_name                     = "ocinetadb"
  db_workload                 = "OLTP"
  compute_model               = "ECPU"
  compute_count               = 2
  data_storage_size_in_gb     = 20
  license_model               = "LICENSE_INCLUDED"
  admin_password              = random_password.adb[0].result # in the state: see OCI-SEC.04 for the Vault-backed way
  subnet_id                   = local.subnet["db"]
  nsg_ids                     = [local.nsg["db"]]
  private_endpoint_label      = "adbprivate"
  is_mtls_connection_required = false
  freeform_tags               = local.tags
}

resource "oci_dns_rrset" "adb" {
  count           = var.enable_private_adb ? 1 : 0
  zone_name_or_id = local.zone_id
  domain          = "adb.internal.example.com"
  rtype           = "A"
  scope           = "PRIVATE"
  view_id         = local.view_id
  items {
    domain = "adb.internal.example.com"
    rtype  = "A"
    rdata  = oci_database_autonomous_database.private[0].private_endpoint_ip
    ttl    = 60
  }
}

# ======================= 8.3 Hybrid DNS: forwarding endpoint =======================
# Fixed (review N21): a forwarding rule needs a forwarding endpoint in a subnet first.
data "oci_core_vcn_dns_resolver_association" "prod" {
  vcn_id = local.prod_vcn_id
}

resource "oci_dns_resolver_endpoint" "forwarder" {
  resolver_id        = data.oci_core_vcn_dns_resolver_association.prod.dns_resolver_id
  name               = "oci_net_forwarder"
  scope              = "PRIVATE"
  endpoint_type      = "VNIC"
  is_forwarding      = true
  is_listening       = false
  subnet_id          = local.subnet["app"]
  forwarding_address = var.forwarder_ip
  nsg_ids            = [oci_core_network_security_group.pe.id]
}

output "objectstorage_fqdns" {
  description = "Use these hostnames from instances in the prod VCN; they resolve to the private endpoint IP."
  value       = oci_objectstorage_private_endpoint.this.fqdns
}

output "objectstorage_pe_ip" {
  value = oci_objectstorage_private_endpoint.this.private_endpoint_ip
}

output "adb_private_ip" {
  value = var.enable_private_adb ? oci_database_autonomous_database.private[0].private_endpoint_ip : "ADB not enabled"
}

output "oci_net_05_forwarding_rules" {
  description = "Paste into OCI-NET.05's terraform.tfvars and re-apply it: the resolver is managed there."
  value       = <<-EOT
    forwarding_rules = [{
      domains              = ["${var.onprem_domain}"]
      target_ips           = ${jsonencode(var.onprem_dns_ips)}
      source_endpoint_name = "${oci_dns_resolver_endpoint.forwarder.name}"
    }]
  EOT
}
