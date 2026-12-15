variable "compartment_ocid" {
  type = string
}

variable "home_region" {
  type        = string
  description = "Your tenancy's home region. Security attribute namespaces, attributes and ZPR policies are created there."
}

# ⚠️ About $2.75 per firewall-hour (Oracle's estimator, 2026), billed from creation.
variable "enable_network_firewall" {
  type    = bool
  default = false
}

variable "firewall_ip" {
  type    = string
  default = "10.100.0.20"
}

variable "spoke_cidrs" {
  type    = list(string)
  default = ["10.20.0.0/16", "10.21.0.0/16"]
}

variable "enable_zpr_configuration" {
  type        = bool
  default     = true
  description = "Turns ZPR on for the tenancy. Set false if it is already on (the call fails if it exists)."
}

variable "enable_zpr_test_instances" {
  type        = bool
  default     = true
  description = "web/app/db endpoints at 10.0.0.10 / 10.0.1.10 / 10.0.2.10 carrying the tier attribute."
}

variable "break_open_db_nsg" {
  type        = bool
  default     = false
  description = "Break-it: let the web NSG reach the DB on 1521. ZPR should still block web > db."
}

variable "enable_vtap" {
  type        = bool
  default     = false
  description = "Mirror the app instance's traffic to a collector VM (needs enable_zpr_test_instances)."
}

variable "instance_shape" {
  type    = string
  default = "VM.Standard.A1.Flex"
}

variable "instance_ocpus" {
  type    = number
  default = 1
}

variable "instance_memory_gbs" {
  type    = number
  default = 2
}

variable "ad_index" {
  type    = number
  default = 0
}

locals {
  tags = { Project = "oci-net-portfolio", Lab = "OCI-NET.04" }
  ns   = "oci-net-tiers"

  hub_fw_subnet_id = one(data.oci_core_subnets.hub_fw.subnets[*].id)
  prod_vcn_id      = one(data.oci_core_vcns.prod.virtual_networks[*].id)
  prod_subnet      = { for s in data.oci_core_subnets.prod.subnets : trimprefix(s.display_name, "oci-net-prod-") => s.id }
  prod_nsg         = { for n in data.oci_core_network_security_groups.prod.network_security_groups : trimprefix(n.display_name, "oci-net-prod-nsg-") => n.id }

  tiers = {
    web = { subnet = "web", ip = "10.0.0.10", port = 8080 }
    app = { subnet = "app", ip = "10.0.1.10", port = 8080 }
    db  = { subnet = "db", ip = "10.0.2.10", port = 1521 }
  }
}

# ---------- Lookups (OCI-NET.01 and .03) ----------
data "oci_core_vcns" "hub" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-hub"
}

data "oci_core_subnets" "hub_fw" {
  compartment_id = var.compartment_ocid
  vcn_id         = one(data.oci_core_vcns.hub.virtual_networks[*].id)
  display_name   = "oci-net-hub-fw-subnet"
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

data "oci_identity_availability_domains" "ads" {
  compartment_id = var.tenancy_ocid
}

data "oci_core_images" "ol9" {
  compartment_id           = var.tenancy_ocid
  operating_system         = "Oracle Linux"
  operating_system_version = "9"
  shape                    = var.instance_shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

# ======================= 4.1 Network Firewall =======================
resource "oci_network_firewall_network_firewall_policy" "this" {
  count          = var.enable_network_firewall ? 1 : 0
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-fw-policy"
  freeform_tags  = local.tags
}

locals {
  pol = var.enable_network_firewall ? oci_network_firewall_network_firewall_policy.this[0].id : null
}

resource "oci_network_firewall_network_firewall_policy_address_list" "spokes" {
  count                      = var.enable_network_firewall ? 1 : 0
  network_firewall_policy_id = local.pol
  name                       = "spokes"
  type                       = "IP"
  addresses                  = var.spoke_cidrs
}

# Fixed (review N4): ports now live in services + service lists; "applications" are ICMP only.
resource "oci_network_firewall_network_firewall_policy_service" "svc" {
  for_each = var.enable_network_firewall ? {
    web-https = [443, 443]
    app-8080  = [8080, 8080]
    db-oracle = [1521, 1522]
  } : {}
  network_firewall_policy_id = local.pol
  name                       = each.key
  type                       = "TCP_SERVICE"
  port_ranges {
    minimum_port = each.value[0]
    maximum_port = each.value[1]
  }
}

resource "oci_network_firewall_network_firewall_policy_service_list" "east_west" {
  count                      = var.enable_network_firewall ? 1 : 0
  network_firewall_policy_id = local.pol
  name                       = "east-west-apps"
  services                   = [oci_network_firewall_network_firewall_policy_service.svc["app-8080"].name, oci_network_firewall_network_firewall_policy_service.svc["db-oracle"].name]
}

resource "oci_network_firewall_network_firewall_policy_url_list" "updates" {
  count                      = var.enable_network_firewall ? 1 : 0
  network_firewall_policy_id = local.pol
  name                       = "allowed-updates"
  urls {
    type    = "SIMPLE"
    pattern = "*.oracle.com"
  }
  urls {
    type    = "SIMPLE"
    pattern = "*.oraclecloud.com"
  }
}

# Fixed (review N5, N6): inspection rides on the allow rule, and the explicit drop is LAST.
# In the source doc an INSPECT-everything rule sat above the drop, so the drop never matched.
resource "oci_network_firewall_network_firewall_policy_security_rule" "east_west" {
  count                      = var.enable_network_firewall ? 1 : 0
  network_firewall_policy_id = local.pol
  name                       = "inspect-spoke-to-spoke-apps"
  action                     = "INSPECT"
  inspection                 = "INTRUSION_DETECTION" # switch to INTRUSION_PREVENTION after ~2 weeks of baselining
  condition {
    source_address      = [oci_network_firewall_network_firewall_policy_address_list.spokes[0].name]
    destination_address = [oci_network_firewall_network_firewall_policy_address_list.spokes[0].name]
    service             = [oci_network_firewall_network_firewall_policy_service_list.east_west[0].name]
  }
}

resource "oci_network_firewall_network_firewall_policy_security_rule" "updates" {
  count                      = var.enable_network_firewall ? 1 : 0
  network_firewall_policy_id = local.pol
  name                       = "allow-oracle-updates"
  action                     = "ALLOW"
  condition {
    source_address = [oci_network_firewall_network_firewall_policy_address_list.spokes[0].name]
    url            = [oci_network_firewall_network_firewall_policy_url_list.updates[0].name]
  }
  position {
    after_rule = oci_network_firewall_network_firewall_policy_security_rule.east_west[0].name
  }
}

resource "oci_network_firewall_network_firewall_policy_security_rule" "deny" {
  count                      = var.enable_network_firewall ? 1 : 0
  network_firewall_policy_id = local.pol
  name                       = "default-deny"
  action                     = "DROP"
  condition {}
  position {
    after_rule = oci_network_firewall_network_firewall_policy_security_rule.updates[0].name
  }
}

resource "oci_network_firewall_network_firewall" "this" {
  count                      = var.enable_network_firewall ? 1 : 0
  compartment_id             = var.compartment_ocid
  display_name               = "oci-net-network-firewall"
  subnet_id                  = local.hub_fw_subnet_id
  ipv4address                = var.firewall_ip
  network_firewall_policy_id = local.pol
  freeform_tags              = local.tags
  depends_on                 = [oci_network_firewall_network_firewall_policy_security_rule.deny]
}

resource "oci_logging_log_group" "fw" {
  count          = var.enable_network_firewall ? 1 : 0
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-fw-logs"
  freeform_tags  = local.tags
}

resource "oci_logging_log" "fw" {
  for_each     = var.enable_network_firewall ? toset(["trafficlog", "threatlog"]) : toset([])
  display_name = "oci-net-fw-${each.key}"
  log_group_id = oci_logging_log_group.fw[0].id
  log_type     = "SERVICE"
  configuration {
    source {
      category    = each.key
      resource    = oci_network_firewall_network_firewall.this[0].id
      service     = "ocinetworkfirewall"
      source_type = "OCISERVICE"
    }
  }
  is_enabled         = true
  retention_duration = 30
}

# ======================= 4.2 Zero Trust Packet Routing =======================
resource "oci_zpr_configuration" "this" {
  provider       = oci.home
  count          = var.enable_zpr_configuration ? 1 : 0
  compartment_id = var.tenancy_ocid
}

resource "oci_security_attribute_security_attribute_namespace" "tiers" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid # root: applies tenancy-wide
  name           = local.ns
  description    = "Application tier labels for ZPR packet-level enforcement"
  freeform_tags  = local.tags
}

# Fixed (review X4): ZPR statements start from the VCN's own attribute, so the namespace needs
# a "vcn" key as well as "tier".
resource "oci_security_attribute_security_attribute" "tier" {
  provider                        = oci.home
  security_attribute_namespace_id = oci_security_attribute_security_attribute_namespace.tiers.id
  name                            = "tier"
  description                     = "Application tier"
  validator {
    validator_type = "ENUM"
    values         = ["web", "app", "db", "admin"]
  }
}

resource "oci_security_attribute_security_attribute" "vcn" {
  provider                        = oci.home
  security_attribute_namespace_id = oci_security_attribute_security_attribute_namespace.tiers.id
  name                            = "vcn"
  description                     = "Which VCN a ZPR statement applies in"
  validator {
    validator_type = "ENUM"
    values         = ["prod"]
  }
}

locals {
  in_prod = "in ${local.ns}.vcn:prod VCN"
}

resource "oci_zpr_zpr_policy" "internet_to_web" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-net-internet-to-web"
  description    = "Internet reaches the web tier (the load balancer in OCI-NET.05) on 80/443"
  statements = [
    "${local.in_prod} allow '0.0.0.0/0' to connect to ${local.ns}.tier:web endpoints with protocol='tcp/443'",
    "${local.in_prod} allow '0.0.0.0/0' to connect to ${local.ns}.tier:web endpoints with protocol='tcp/80'",
  ]
  depends_on = [oci_security_attribute_security_attribute.tier, oci_security_attribute_security_attribute.vcn, oci_zpr_configuration.this]
}

resource "oci_zpr_zpr_policy" "web_to_app" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-net-web-to-app"
  description    = "Web tier to app tier on 8080"
  statements = [
    "${local.in_prod} allow ${local.ns}.tier:web endpoints to connect to ${local.ns}.tier:app endpoints with protocol='tcp/8080'",
  ]
  depends_on = [oci_zpr_zpr_policy.internet_to_web]
}

resource "oci_zpr_zpr_policy" "app_to_db" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-net-app-to-db"
  description    = "App tier to Oracle DB on 1521-1522"
  statements = [
    "${local.in_prod} allow ${local.ns}.tier:app endpoints to connect to ${local.ns}.tier:db endpoints with protocol='tcp/1521-1522'",
    # OCI-NET.05's network load balancer sits in the db subnet without a label; its health
    # checks need this to reach the db endpoint once ZPR enforces.
    "${local.in_prod} allow '10.0.2.0/24' to connect to ${local.ns}.tier:db endpoints with protocol='tcp/1521-1522'",
  ]
  depends_on = [oci_zpr_zpr_policy.web_to_app]
}

# ZPR does have "deny", evaluated before allows (review N9). Web > db is already not allowed;
# the explicit deny records the intent so nobody adds an allow by accident.
resource "oci_zpr_zpr_policy" "deny_web_to_db" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-net-deny-web-to-db"
  description    = "Web tier must never talk to the DB directly"
  statements = [
    "${local.in_prod} deny ${local.ns}.tier:web endpoints to connect to ${local.ns}.tier:db endpoints",
  ]
  depends_on = [oci_zpr_zpr_policy.app_to_db]
}

# Fixed (review X5): attributes go on endpoints (here, instances), not on subnets.
resource "oci_core_instance" "tier" {
  for_each            = var.enable_zpr_test_instances ? local.tiers : {}
  compartment_id      = var.compartment_ocid
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[var.ad_index].name
  display_name        = "oci-net-zpr-${each.key}"
  shape               = var.instance_shape
  dynamic "shape_config" {
    for_each = can(regex("Flex", var.instance_shape)) ? [1] : []
    content {
      ocpus         = var.instance_ocpus
      memory_in_gbs = var.instance_memory_gbs
    }
  }
  create_vnic_details {
    subnet_id        = local.prod_subnet[each.value.subnet]
    private_ip       = each.value.ip
    assign_public_ip = false
    nsg_ids          = [local.prod_nsg[each.key]]
  }
  security_attributes = {
    "${local.ns}.tier.value" = each.key
    "${local.ns}.tier.mode"  = "enforce"
  }
  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ol9.images[0].id
  }
  metadata = {
    user_data = base64encode(templatefile("${path.module}/listener-cloud-init.sh.tftpl", { port = each.value.port }))
  }
  freeform_tags = local.tags
  depends_on    = [oci_zpr_zpr_policy.deny_web_to_db]
}

# Break-it: open the NSG layer so only ZPR stands between web and db.
resource "oci_core_network_security_group_security_rule" "break_db_from_web" {
  count                     = var.break_open_db_nsg ? 1 : 0
  network_security_group_id = local.prod_nsg["db"]
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = local.prod_nsg["web"]
  description               = "BREAK-IT (OCI-NET.04): web NSG to DB. Remove after the test."
  tcp_options {
    destination_port_range {
      min = 1521
      max = 1522
    }
  }
}

resource "oci_vn_monitoring_path_analyzer_test" "zpr" {
  for_each = {
    "web-to-app-8080 (expect allowed)" = ["10.0.0.10", "10.0.1.10", 8080]
    "app-to-db-1521 (expect allowed)"  = ["10.0.1.10", "10.0.2.10", 1521]
    "web-to-db-1521 (expect denied)"   = ["10.0.0.10", "10.0.2.10", 1521]
  }
  compartment_id = var.compartment_ocid
  display_name   = "zpr ${each.key}"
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

# ======================= 4.3 VTAP traffic mirroring =======================
resource "oci_core_capture_filter" "all" {
  count          = var.enable_vtap ? 1 : 0
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-capture-all"
  filter_type    = "VTAP"
  vtap_capture_filter_rules {
    traffic_direction = "INGRESS"
    rule_action       = "INCLUDE"
  }
  vtap_capture_filter_rules {
    traffic_direction = "EGRESS"
    rule_action       = "INCLUDE"
  }
  freeform_tags = local.tags
}

resource "oci_core_network_security_group" "collector" {
  count          = var.enable_vtap ? 1 : 0
  compartment_id = var.compartment_ocid
  vcn_id         = local.prod_vcn_id
  display_name   = "oci-net-vtap-collector-nsg"
  freeform_tags  = local.tags
}

resource "oci_core_network_security_group_security_rule" "vxlan" {
  count                     = var.enable_vtap ? 1 : 0
  network_security_group_id = oci_core_network_security_group.collector[0].id
  direction                 = "INGRESS"
  protocol                  = "17"
  source_type               = "CIDR_BLOCK"
  source                    = "10.0.0.0/16"
  description               = "VXLAN-encapsulated mirror traffic"
  udp_options {
    destination_port_range {
      min = 4789
      max = 4789
    }
  }
}

resource "oci_core_instance" "collector" {
  count               = var.enable_vtap ? 1 : 0
  compartment_id      = var.compartment_ocid
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[var.ad_index].name
  display_name        = "oci-net-vtap-collector"
  shape               = var.instance_shape
  dynamic "shape_config" {
    for_each = can(regex("Flex", var.instance_shape)) ? [1] : []
    content {
      ocpus         = var.instance_ocpus
      memory_in_gbs = var.instance_memory_gbs
    }
  }
  create_vnic_details {
    subnet_id        = local.prod_subnet["app"]
    private_ip       = "10.0.1.20"
    assign_public_ip = false
    nsg_ids          = [oci_core_network_security_group.collector[0].id]
  }
  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ol9.images[0].id
  }
  freeform_tags = local.tags
}

data "oci_core_vnic_attachments" "app" {
  count          = var.enable_vtap && var.enable_zpr_test_instances ? 1 : 0
  compartment_id = var.compartment_ocid
  instance_id    = oci_core_instance.tier["app"].id
}

data "oci_core_vnic_attachments" "collector" {
  count          = var.enable_vtap ? 1 : 0
  compartment_id = var.compartment_ocid
  instance_id    = oci_core_instance.collector[0].id
}

resource "oci_core_vtap" "app" {
  count             = var.enable_vtap && var.enable_zpr_test_instances ? 1 : 0
  compartment_id    = var.compartment_ocid
  display_name      = "oci-net-app-vtap"
  vcn_id            = local.prod_vcn_id
  capture_filter_id = oci_core_capture_filter.all[0].id
  source_type       = "VNIC"
  source_id         = data.oci_core_vnic_attachments.app[0].vnic_attachments[0].vnic_id
  target_type       = "VNIC"
  target_id         = data.oci_core_vnic_attachments.collector[0].vnic_attachments[0].vnic_id
  traffic_mode      = "DEFAULT"
  is_vtap_enabled   = true
  freeform_tags     = local.tags
}

output "next_steps" {
  value = [
    "1. Re-apply OCI-NET.01 with zpr_vcn_value = \"prod\" so ZPR statements apply in the prod VCN.",
    var.enable_network_firewall ? "2. Re-apply OCI-NET.03 with next_hop_ip = \"${var.firewall_ip}\" and deploy_router_vm = false." : "2. (Network Firewall off: OCI-NET.03 keeps the forwarding VM as next hop.)",
    "3. Run the Path Analyzer tests listed in path_analyzer_tests.",
  ]
}

output "path_analyzer_tests" {
  value = { for k, t in oci_vn_monitoring_path_analyzer_test.zpr : k => t.id }
}
