variable "parent_compartment_ocid" {
  type    = string
  default = null
}

variable "enable_zpr_configuration" {
  type        = bool
  default     = true
  description = "Turns ZPR on for the tenancy. Set false if it is already on (OCI-NET.04 or the console)."
}

variable "break_open_db_nsg" {
  type        = bool
  default     = false
  description = "Break-it: let the DMZ reach the DB on 1521 at the NSG layer, so only ZPR blocks web > db."
}

locals {
  parent = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  tags   = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.08" }
  c      = { for x in data.oci_identity_compartments.sec.compartments : trimprefix(x.name, "oci-sec-") => x.id }
  ns     = "oci-sec-tiers"

  hub   = "${local.ns}.vcn:hub"
  spoke = "${local.ns}.vcn:spoke"
  web   = "${local.ns}.tier:web"
  app   = "${local.ns}.tier:app"
  db    = "${local.ns}.tier:db"
}

data "oci_identity_compartments" "sec" {
  compartment_id = local.parent
  filter {
    name   = "name"
    values = ["oci-sec-network"]
  }
}

data "oci_core_vcns" "spoke" {
  compartment_id = local.c.network
  display_name   = "oci-sec-spoke-vcn"
}

data "oci_core_network_security_groups" "db" {
  compartment_id = local.c.network
  vcn_id         = one(data.oci_core_vcns.spoke.virtual_networks[*].id)
  display_name   = "oci-sec-nsg-db"
}

# ======================= 8.1 Namespace and attributes =======================
resource "oci_zpr_configuration" "this" {
  provider       = oci.home
  count          = var.enable_zpr_configuration ? 1 : 0
  compartment_id = var.tenancy_ocid
}

resource "oci_security_attribute_security_attribute_namespace" "tiers" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = local.ns
  description    = "Tier and VCN labels for ZPR (security portfolio)"
  freeform_tags  = local.tags
}

resource "oci_security_attribute_security_attribute" "tier" {
  provider                        = oci.home
  security_attribute_namespace_id = oci_security_attribute_security_attribute_namespace.tiers.id
  name                            = "tier"
  description                     = "Application tier of an endpoint"
  validator {
    validator_type = "ENUM"
    values         = ["web", "app", "db"]
  }
}

resource "oci_security_attribute_security_attribute" "vcn" {
  provider                        = oci.home
  security_attribute_namespace_id = oci_security_attribute_security_attribute_namespace.tiers.id
  name                            = "vcn"
  description                     = "Which VCN a ZPR statement applies in"
  validator {
    validator_type = "ENUM"
    values         = ["hub", "spoke"]
  }
}

# ======================= 8.2 Policies =======================
# Fixed (review X4): the doc's statements weren't valid ZPR. These follow Oracle's grammar:
#   in <vcn attr> VCN allow <src> endpoints to connect to <dst> endpoints with protocol='tcp/<port>'
# and the cross-VCN form (Feb 2026):
#   allow <src> endpoints in <vcn attr> VCN to connect to <dst> endpoints with protocol=... in <vcn attr> VCN
resource "oci_zpr_zpr_policy" "web_tier" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-web-tier"
  description    = "Load balancer (DMZ subnet) to the web endpoint"
  statements = [
    "in ${local.hub} VCN allow '10.0.0.0/24' to connect to ${local.web} endpoints with protocol='tcp/8080'",
  ]
  depends_on = [oci_security_attribute_security_attribute.tier, oci_security_attribute_security_attribute.vcn, oci_zpr_configuration.this]
}

resource "oci_zpr_zpr_policy" "web_to_app" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-web-to-app"
  description    = "Hub web tier to spoke app tier, across VCNs"
  statements = [
    "allow ${local.web} endpoints in ${local.hub} VCN to connect to ${local.app} endpoints with protocol='tcp/8080' in ${local.spoke} VCN",
  ]
  depends_on = [oci_zpr_zpr_policy.web_tier]
}

resource "oci_zpr_zpr_policy" "app_to_db" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-app-to-db"
  description    = "App tier to Oracle DB, inside the spoke"
  statements = [
    "in ${local.spoke} VCN allow ${local.app} endpoints to connect to ${local.db} endpoints with protocol='tcp/1521-1522'",
  ]
  depends_on = [oci_zpr_zpr_policy.web_to_app]
}

resource "oci_zpr_zpr_policy" "admin" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-bastion-ssh"
  description    = "Bastion sessions (private IP in the app subnet) to app and db endpoints"
  statements = [
    "in ${local.spoke} VCN allow '10.1.0.0/24' to connect to ${local.app} endpoints with protocol='tcp/22'",
    "in ${local.spoke} VCN allow '10.1.0.0/24' to connect to ${local.db} endpoints with protocol='tcp/22'",
  ]
  depends_on = [oci_zpr_zpr_policy.app_to_db]
}

# There is deliberately no web > db statement: with ZPR on, anything not allowed is dropped.

# Break-it: open the NSG path so the only thing stopping web > db is ZPR.
resource "oci_core_network_security_group_security_rule" "break_db" {
  count                     = var.break_open_db_nsg ? 1 : 0
  network_security_group_id = one(data.oci_core_network_security_groups.db.network_security_groups[*].id)
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.0.0/24"
  description               = "BREAK-IT (OCI-SEC.08): DMZ to DB. Remove after the test."
  tcp_options {
    destination_port_range {
      min = 1521
      max = 1522
    }
  }
}

# ======================= 8.3 Proof =======================
resource "oci_vn_monitoring_path_analyzer_test" "zpr" {
  for_each = {
    "web-to-app-8080 (expect allowed)"       = ["10.0.0.10", "10.1.0.10", 8080]
    "app-to-db-1521 (expect allowed)"        = ["10.1.0.10", "10.1.1.10", 1521]
    "web-to-db-1521 (expect denied by ZPR)"  = ["10.0.0.10", "10.1.1.10", 1521]
    "web-to-app-22 (expect denied: no rule)" = ["10.0.0.10", "10.1.0.10", 22]
  }
  compartment_id = local.c.network
  display_name   = "oci-sec ${each.key}"
  protocol       = 6
  source_endpoint {
    type    = "IP_ADDRESS"
    address = each.value[0]
  }
  destination_endpoint {
    type    = "IP_ADDRESS"
    address = each.value[1]
  }
  protocol_parameters {
    type             = "TCP"
    destination_port = each.value[2]
  }
  freeform_tags = local.tags
}

output "next_step" {
  value = "Re-apply OCI-SEC.02 with zpr_attributes = true. That labels the VCNs (vcn) and the test endpoints (tier); ZPR starts enforcing on them."
}

output "path_analyzer_tests" {
  value = { for k, t in oci_vn_monitoring_path_analyzer_test.zpr : k => t.id }
}
