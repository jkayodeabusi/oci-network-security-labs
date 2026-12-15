variable "parent_compartment_ocid" {
  type        = string
  default     = null
  description = "Parent of the OCI-SEC.01 compartments. Null = tenancy root."
}

variable "bastion_client_cidr" {
  type        = string
  description = "Your public IP as x.x.x.x/32 (find it with: curl -s https://checkip.amazonaws.com). 0.0.0.0/0 is refused."
  validation {
    condition     = can(cidrhost(var.bastion_client_cidr, 0)) && var.bastion_client_cidr != "0.0.0.0/0" && !startswith(var.bastion_client_cidr, "10.")
    error_message = "Use your public IP /32. Fixed (review S7): the client list holds public addresses, so 10.0.0.0/8 or 0.0.0.0/0 is wrong."
  }
}

variable "router_ip" {
  type    = string
  default = "10.0.1.10"
}

variable "enable_test_instances" {
  type        = bool
  default     = true
  description = "web 10.0.0.10 (DMZ), app 10.1.0.10, db 10.1.1.10: the endpoints OCI-SEC.08 labels for ZPR."
}

variable "zpr_attributes" {
  type        = bool
  default     = false
  description = "OCI-SEC.08 sets true: VCNs and test instances get oci-sec-tiers attributes (namespace must exist)."
}

variable "zpr_mode" {
  type    = string
  default = "enforce"
}

variable "enable_waf" {
  type    = bool
  default = true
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
  parent = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  comp   = one(data.oci_identity_compartments.network.compartments[*].id)
  tags   = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.02" }
  osn    = data.oci_core_services.osn.services[0]

  hub_cidr   = "10.0.0.0/16"
  dmz_cidr   = "10.0.0.0/24"
  fw_cidr    = "10.0.1.0/24"
  spoke_cidr = "10.1.0.0/16"
  app_cidr   = "10.1.0.0/24"
  db_cidr    = "10.1.1.0/24"

  zpr = {
    "oci-sec-tiers.vcn.mode" = var.zpr_mode
  }
}

data "oci_identity_compartments" "network" {
  compartment_id = local.parent
  name           = "oci-sec-network"
}

data "oci_core_services" "osn" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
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

# ======================= 2.1 Hub VCN =======================
resource "oci_core_vcn" "hub" {
  compartment_id      = local.comp
  display_name        = "oci-sec-hub-vcn"
  cidr_blocks         = [local.hub_cidr]
  dns_label           = "hub"
  security_attributes = var.zpr_attributes ? merge(local.zpr, { "oci-sec-tiers.vcn.value" = "hub" }) : {}
  freeform_tags       = local.tags
}

resource "oci_core_internet_gateway" "hub" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-igw"
  enabled        = true
  freeform_tags  = local.tags
}

resource "oci_core_nat_gateway" "hub" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-nat"
  route_table_id = oci_core_route_table.nat_return.id
  freeform_tags  = local.tags
}

resource "oci_core_service_gateway" "hub" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-sgw"
  services {
    service_id = local.osn.id
  }
  freeform_tags = local.tags
}

data "oci_core_private_ips" "router" {
  ip_address = var.router_ip
  subnet_id  = oci_core_subnet.fw.id
  depends_on = [oci_core_instance.router]
}

locals {
  router_ip_id = one(data.oci_core_private_ips.router.private_ips[*].id)
}

# Fixed (review S20): the DMZ needs a route to the spoke, or Path Analyzer fails on routing
# before ZPR is ever tested. It goes through the router so both directions cross one point.
resource "oci_core_route_table" "dmz" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-dmz-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.hub.id
  }
  route_rules {
    destination       = local.spoke_cidr
    destination_type  = "CIDR_BLOCK"
    network_entity_id = local.router_ip_id
    description       = "Spoke via the inspection point"
  }
  freeform_tags = local.tags
}

resource "oci_core_route_table" "fw" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-fw-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.hub.id
  }
  route_rules {
    destination       = local.osn.cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.hub.id
  }
  route_rules {
    destination       = local.spoke_cidr
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_drg.this.id
  }
  freeform_tags = local.tags
}

# On the hub's DRG attachment: everything arriving from the spoke goes to the router first.
resource "oci_core_route_table" "hub_ingress" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-drg-ingress-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = local.router_ip_id
  }
  route_rules {
    destination       = local.dmz_cidr
    destination_type  = "CIDR_BLOCK"
    network_entity_id = local.router_ip_id
    description       = "Intra-VCN route: spoke > DMZ also crosses the router"
  }
  freeform_tags = local.tags
}

resource "oci_core_route_table" "nat_return" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-nat-return-rt"
  route_rules {
    destination       = local.spoke_cidr
    destination_type  = "CIDR_BLOCK"
    network_entity_id = local.router_ip_id
  }
  freeform_tags = local.tags
}

# Fixed (review X9): security lists and NSGs are a union, so lists carry ICMP only and every
# port opening is an NSG rule. The one exception is the forwarding subnet: the router must
# accept packets for any address it forwards.
resource "oci_core_security_list" "dmz" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-dmz-sl"
  ingress_security_rules {
    protocol = "1"
    source   = "10.0.0.0/8"
    icmp_options {
      type = 8
    }
  }
  ingress_security_rules {
    protocol = "1"
    source   = "0.0.0.0/0"
    icmp_options {
      type = 3
      code = 4
    }
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
  freeform_tags = local.tags
}

resource "oci_core_security_list" "fw" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-hub-fw-sl"
  ingress_security_rules {
    protocol    = "all"
    source      = "10.0.0.0/8"
    description = "Forwarded traffic between hub and spoke"
  }
  ingress_security_rules {
    protocol = "1"
    source   = "0.0.0.0/0"
    icmp_options {
      type = 3
      code = 4
    }
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
  freeform_tags = local.tags
}

resource "oci_core_subnet" "dmz" {
  compartment_id    = local.comp
  vcn_id            = oci_core_vcn.hub.id
  display_name      = "oci-sec-hub-dmz"
  cidr_block        = local.dmz_cidr
  dns_label         = "dmz"
  security_list_ids = [oci_core_security_list.dmz.id]
  freeform_tags     = local.tags
  lifecycle {
    ignore_changes = [route_table_id]
  }
}

resource "oci_core_route_table_attachment" "dmz" {
  subnet_id      = oci_core_subnet.dmz.id
  route_table_id = oci_core_route_table.dmz.id
}

resource "oci_core_subnet" "fw" {
  compartment_id             = local.comp
  vcn_id                     = oci_core_vcn.hub.id
  display_name               = "oci-sec-hub-fw"
  cidr_block                 = local.fw_cidr
  dns_label                  = "fw"
  prohibit_public_ip_on_vnic = true
  security_list_ids          = [oci_core_security_list.fw.id]
  freeform_tags              = local.tags
  # Route table attached below: attaching here makes a loop (subnet > NAT > return table > router IP > subnet).
  lifecycle {
    ignore_changes = [route_table_id]
  }
}

resource "oci_core_route_table_attachment" "fw" {
  subnet_id      = oci_core_subnet.fw.id
  route_table_id = oci_core_route_table.fw.id
}

resource "oci_core_instance" "router" {
  compartment_id      = local.comp
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[var.ad_index].name
  display_name        = "oci-sec-hub-router"
  shape               = var.instance_shape
  dynamic "shape_config" {
    for_each = can(regex("Flex", var.instance_shape)) ? [1] : []
    content {
      ocpus         = var.instance_ocpus
      memory_in_gbs = var.instance_memory_gbs
    }
  }
  create_vnic_details {
    subnet_id              = oci_core_subnet.fw.id
    private_ip             = var.router_ip
    assign_public_ip       = false
    skip_source_dest_check = true
  }
  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ol9.images[0].id
  }
  metadata = {
    user_data = base64encode(<<-EOT
      #!/bin/bash
      # Stand-in for a firewall: forwards packets between hub and spoke.
      echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/99-forward.conf
      sysctl --system
      systemctl disable --now firewalld
    EOT
    )
  }
  freeform_tags = local.tags
}

# ======================= 2.2 Spoke VCN + DRG =======================
resource "oci_core_vcn" "spoke" {
  compartment_id      = local.comp
  display_name        = "oci-sec-spoke-vcn"
  cidr_blocks         = [local.spoke_cidr]
  dns_label           = "spoke"
  security_attributes = var.zpr_attributes ? merge(local.zpr, { "oci-sec-tiers.vcn.value" = "spoke" }) : {}
  freeform_tags       = local.tags
}

resource "oci_core_drg" "this" {
  compartment_id = local.comp
  display_name   = "oci-sec-drg"
  freeform_tags  = local.tags
}

resource "oci_core_route_table" "spoke" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.spoke.id
  display_name   = "oci-sec-spoke-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_drg.this.id
  }
  freeform_tags = local.tags
}

resource "oci_core_security_list" "spoke" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.spoke.id
  display_name   = "oci-sec-spoke-sl"
  ingress_security_rules {
    protocol = "1"
    source   = "10.0.0.0/8"
    icmp_options {
      type = 8
    }
  }
  ingress_security_rules {
    protocol = "1"
    source   = "0.0.0.0/0"
    icmp_options {
      type = 3
      code = 4
    }
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
  freeform_tags = local.tags
}

resource "oci_core_subnet" "spoke" {
  for_each                   = { app = local.app_cidr, db = local.db_cidr }
  compartment_id             = local.comp
  vcn_id                     = oci_core_vcn.spoke.id
  display_name               = "oci-sec-spoke-${each.key}"
  cidr_block                 = each.value
  dns_label                  = each.key
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.spoke.id
  security_list_ids          = [oci_core_security_list.spoke.id]
  freeform_tags              = local.tags
}

resource "oci_core_drg_route_table" "from_hub" {
  drg_id        = oci_core_drg.this.id
  display_name  = "oci-sec-drg-rt-from-hub"
  freeform_tags = local.tags
}

resource "oci_core_drg_route_table" "from_spoke" {
  drg_id        = oci_core_drg.this.id
  display_name  = "oci-sec-drg-rt-from-spoke"
  freeform_tags = local.tags
}

resource "oci_core_drg_attachment" "hub" {
  drg_id             = oci_core_drg.this.id
  display_name       = "hub-attach"
  drg_route_table_id = oci_core_drg_route_table.from_hub.id
  network_details {
    id             = oci_core_vcn.hub.id
    type           = "VCN"
    route_table_id = oci_core_route_table.hub_ingress.id
  }
  freeform_tags = local.tags
}

resource "oci_core_drg_attachment" "spoke" {
  drg_id             = oci_core_drg.this.id
  display_name       = "spoke-attach"
  drg_route_table_id = oci_core_drg_route_table.from_spoke.id
  network_details {
    id   = oci_core_vcn.spoke.id
    type = "VCN"
  }
  freeform_tags = local.tags
}

resource "oci_core_drg_route_table_route_rule" "hub_to_spoke" {
  drg_route_table_id         = oci_core_drg_route_table.from_hub.id
  destination                = local.spoke_cidr
  destination_type           = "CIDR_BLOCK"
  next_hop_drg_attachment_id = oci_core_drg_attachment.spoke.id
}

resource "oci_core_drg_route_table_route_rule" "spoke_to_hub" {
  drg_route_table_id         = oci_core_drg_route_table.from_spoke.id
  destination                = "0.0.0.0/0"
  destination_type           = "CIDR_BLOCK"
  next_hop_drg_attachment_id = oci_core_drg_attachment.hub.id
}

# ======================= 2.3 NSGs =======================
resource "oci_core_network_security_group" "web" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-sec-nsg-web"
  freeform_tags  = local.tags
}

resource "oci_core_network_security_group" "app" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.spoke.id
  display_name   = "oci-sec-nsg-app"
  freeform_tags  = local.tags
}

resource "oci_core_network_security_group" "db" {
  compartment_id = local.comp
  vcn_id         = oci_core_vcn.spoke.id
  display_name   = "oci-sec-nsg-db"
  freeform_tags  = local.tags
}

locals {
  nsg_rules = {
    web-https = { nsg = "web", src_type = "CIDR_BLOCK", src = "0.0.0.0/0", min = 443, max = 443, desc = "HTTPS from the internet" }
    web-http  = { nsg = "web", src_type = "CIDR_BLOCK", src = "0.0.0.0/0", min = 80, max = 80, desc = "HTTP from the internet" }
    web-8080  = { nsg = "web", src_type = "CIDR_BLOCK", src = local.dmz_cidr, min = 8080, max = 8080, desc = "LB health checks to the web test endpoint" }
    # Fixed (review S6): an NSG rule can't name an NSG in another VCN. The DMZ CIDR stands in;
    # OCI-SEC.08 adds identity-based control with ZPR.
    app-from-dmz = { nsg = "app", src_type = "CIDR_BLOCK", src = local.dmz_cidr, min = 8080, max = 8080, desc = "App tier accepts only from the hub DMZ" }
    db-from-app  = { nsg = "db", src_type = "NETWORK_SECURITY_GROUP", src = "app", min = 1521, max = 1522, desc = "DB accepts only from the app NSG" }
  }
  nsg_id = {
    web = oci_core_network_security_group.web.id
    app = oci_core_network_security_group.app.id
    db  = oci_core_network_security_group.db.id
  }
}

resource "oci_core_network_security_group_security_rule" "in" {
  for_each                  = local.nsg_rules
  network_security_group_id = local.nsg_id[each.value.nsg]
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = each.value.src_type
  source                    = each.value.src_type == "NETWORK_SECURITY_GROUP" ? local.nsg_id[each.value.src] : each.value.src
  description               = each.value.desc
  tcp_options {
    destination_port_range {
      min = each.value.min
      max = each.value.max
    }
  }
}

resource "oci_core_network_security_group_security_rule" "out" {
  for_each                  = local.nsg_id
  network_security_group_id = each.value
  direction                 = "EGRESS"
  protocol                  = "all"
  destination_type          = "CIDR_BLOCK"
  destination               = "0.0.0.0/0"
}

# ======================= Test endpoints (labelled by OCI-SEC.08) =======================
locals {
  endpoints = {
    web = { subnet = oci_core_subnet.dmz.id, ip = "10.0.0.10", port = 8080, nsg = "web", public = false }
    app = { subnet = oci_core_subnet.spoke["app"].id, ip = "10.1.0.10", port = 8080, nsg = "app", public = false }
    db  = { subnet = oci_core_subnet.spoke["db"].id, ip = "10.1.1.10", port = 1521, nsg = "db", public = false }
  }
}

resource "oci_core_instance" "endpoint" {
  for_each            = var.enable_test_instances ? local.endpoints : {}
  compartment_id      = local.comp
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[var.ad_index].name
  display_name        = "oci-sec-${each.key}-endpoint"
  shape               = var.instance_shape
  dynamic "shape_config" {
    for_each = can(regex("Flex", var.instance_shape)) ? [1] : []
    content {
      ocpus         = var.instance_ocpus
      memory_in_gbs = var.instance_memory_gbs
    }
  }
  create_vnic_details {
    subnet_id        = each.value.subnet
    private_ip       = each.value.ip
    assign_public_ip = each.value.public
    nsg_ids          = [local.nsg_id[each.value.nsg]]
  }
  security_attributes = var.zpr_attributes ? {
    "oci-sec-tiers.tier.value" = each.key
    "oci-sec-tiers.tier.mode"  = var.zpr_mode
  } : {}
  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ol9.images[0].id
  }
  agent_config {
    plugins_config {
      name          = "Bastion"
      desired_state = "ENABLED" # managed SSH sessions need the Bastion plugin
    }
  }
  metadata = {
    user_data = base64encode(templatefile("${path.module}/listener-cloud-init.sh.tftpl", { port = each.value.port }))
  }
  freeform_tags = local.tags
}

# ======================= 2.4 Bastion =======================
resource "oci_bastion_bastion" "this" {
  compartment_id               = local.comp
  name                         = "ocisecbastion"
  bastion_type                 = "standard"
  target_subnet_id             = oci_core_subnet.spoke["app"].id
  client_cidr_block_allow_list = [var.bastion_client_cidr]
  max_session_ttl_in_seconds   = 3600
  freeform_tags                = local.tags
}

# SSH only from the Bastion's own private IP, and only to the spoke tiers.
resource "oci_core_network_security_group_security_rule" "ssh_from_bastion" {
  for_each                  = { app = oci_core_network_security_group.app.id, db = oci_core_network_security_group.db.id }
  network_security_group_id = each.value
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "CIDR_BLOCK"
  source                    = "${oci_bastion_bastion.this.private_endpoint_ip_address}/32"
  description               = "SSH from OCI Bastion sessions only"
  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

# ======================= 2.5 Load balancer + WAF =======================
resource "oci_load_balancer_load_balancer" "dmz" {
  compartment_id             = local.comp
  display_name               = "oci-sec-dmz-lb"
  shape                      = "flexible"
  subnet_ids                 = [oci_core_subnet.dmz.id]
  network_security_group_ids = [oci_core_network_security_group.web.id]
  shape_details {
    minimum_bandwidth_in_mbps = 10
    maximum_bandwidth_in_mbps = 10
  }
  freeform_tags = local.tags
}

resource "oci_load_balancer_backend_set" "web" {
  load_balancer_id = oci_load_balancer_load_balancer.dmz.id
  name             = "oci-sec-web-backends"
  policy           = "ROUND_ROBIN"
  health_checker {
    protocol    = "HTTP"
    port        = 8080
    url_path    = "/health"
    return_code = 200
  }
}

resource "oci_load_balancer_backend" "web" {
  load_balancer_id = oci_load_balancer_load_balancer.dmz.id
  backendset_name  = oci_load_balancer_backend_set.web.name
  ip_address       = "10.0.0.10"
  port             = 8080
}

resource "oci_load_balancer_listener" "http" {
  load_balancer_id         = oci_load_balancer_load_balancer.dmz.id
  name                     = "oci-sec-http"
  default_backend_set_name = oci_load_balancer_backend_set.web.name
  port                     = 80
  protocol                 = "HTTP"
}

# Fixed (review S8): capability keys and versions come from Oracle's own list, not from memory.
locals {
  waf_keys = {
    "9300000" = "Local File Inclusion"
    "9320000" = "Remote Code Execution (Unix)"
    "9320001" = "Remote Code Execution (Windows)"
    "9330000" = "PHP injection"
    "9410000" = "Cross-site scripting"
    "9420000" = "SQL injection"
  }
}

data "oci_waf_protection_capabilities" "cap" {
  for_each          = var.enable_waf ? local.waf_keys : {}
  compartment_id    = local.comp
  key               = each.key
  is_latest_version = [true]
}

resource "oci_waf_web_app_firewall_policy" "this" {
  count          = var.enable_waf ? 1 : 0
  compartment_id = local.comp
  display_name   = "oci-sec-waf-policy"

  actions {
    name = "Pre-configured Check Action"
    type = "CHECK"
  }
  actions {
    name = "Pre-configured Allow Action"
    type = "ALLOW"
  }
  actions {
    name = "block-403"
    type = "RETURN_HTTP_RESPONSE"
    code = 403
    body {
      type = "STATIC_TEXT"
      text = "{\"blocked\": \"oci-sec-waf\"}"
    }
    headers {
      name  = "Content-Type"
      value = "application/json"
    }
  }
  actions {
    name = "rate-limit-429"
    type = "RETURN_HTTP_RESPONSE"
    code = 429
    body {
      type = "STATIC_TEXT"
      text = "{\"blocked\": \"rate limit\"}"
    }
  }

  request_protection {
    rules {
      name                       = "owasp-core"
      type                       = "PROTECTION"
      action_name                = "block-403"
      is_body_inspection_enabled = true
      dynamic "protection_capabilities" {
        for_each = data.oci_waf_protection_capabilities.cap
        content {
          key     = protection_capabilities.key
          version = protection_capabilities.value.protection_capability_collection[0].items[0].version
        }
      }
    }
  }

  request_rate_limiting {
    rules {
      name        = "1000-per-minute-per-ip"
      type        = "REQUEST_RATE_LIMITING"
      action_name = "rate-limit-429"
      configurations {
        period_in_seconds          = 60
        requests_limit             = 1000
        action_duration_in_seconds = 300
      }
    }
  }
  freeform_tags = local.tags
}

resource "oci_waf_web_app_firewall" "lb" {
  count                      = var.enable_waf ? 1 : 0
  compartment_id             = local.comp
  display_name               = "oci-sec-waf-on-dmz-lb"
  backend_type               = "LOAD_BALANCER"
  load_balancer_id           = oci_load_balancer_load_balancer.dmz.id
  web_app_firewall_policy_id = oci_waf_web_app_firewall_policy.this[0].id
  freeform_tags              = local.tags
}

locals {
  lb_ip = one([for i in oci_load_balancer_load_balancer.dmz.ip_address_details : i.ip_address if i.is_public])
}

output "lb_public_ip" {
  value = local.lb_ip
}

output "waf_tests" {
  value = [
    "curl -s -o /dev/null -w '%%{http_code}\\n' http://${local.lb_ip}/health                         # 200",
    "curl -s -o /dev/null -w '%%{http_code}\\n' \"http://${local.lb_ip}/?id=1%%27%%20OR%%20%%271%%27=%%271\"   # 403 (SQLi)",
    "curl -s -o /dev/null -w '%%{http_code}\\n' \"http://${local.lb_ip}/?q=%%3Cscript%%3Ealert(1)%%3C/script%%3E\"  # 403 (XSS)",
    "curl -s -o /dev/null -w '%%{http_code}\\n' \"http://${local.lb_ip}/?file=../../../../etc/passwd\"  # 403 (LFI)",
  ]
}

output "bastion_session_hint" {
  value = "Identity & Security > Bastion > ocisecbastion > Create session > Managed SSH > target oci-sec-app-endpoint (10.1.0.10)."
}

output "drg_id" {
  value = oci_core_drg.this.id
}
