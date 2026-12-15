variable "compartment_ocid" {
  type = string
}

variable "hub_cidr" {
  type    = string
  default = "10.100.0.0/16"
}

# Fixed (review X1): the source doc reused 10.0/16 and 10.1/16, which OCI-NET.01 already
# attaches to the same DRG. The spokes get their own ranges.
variable "spokes" {
  type = map(string)
  default = {
    a = "10.20.0.0/16"
    b = "10.21.0.0/16"
  }
}

# Fixed (review X2): a DRG attachment's VCN route table may only target a private IP, a
# service gateway or an LPG. Spoke traffic therefore needs a next hop in the hub:
# 10.100.0.10 = the forwarding VM below; 10.100.0.20 = the Network Firewall from OCI-NET.04.
variable "next_hop_ip" {
  type    = string
  default = "10.100.0.10"
}

variable "deploy_router_vm" {
  type        = bool
  default     = true
  description = "The forwarding VM. Set false once next_hop_ip points at the Network Firewall."
}

variable "enable_test_instances" {
  type        = bool
  default     = false
  description = "One small web server (port 8080) in each spoke at .0.10, for curl and Path Analyzer by instance."
}

variable "extra_hub_to_drg_cidrs" {
  type        = list(string)
  default     = []
  description = "More ranges the hub sends back to the DRG, for example [\"10.200.0.0/16\"] for the DR region (OCI-NET.07) or the on-prem range."
}

variable "instance_shape" {
  type    = string
  default = "VM.Standard.A1.Flex" # Always Free: 4 OCPU / 24 GB across the tenancy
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
  tags      = { Project = "oci-net-portfolio", Lab = "OCI-NET.03" }
  drg_id    = one(data.oci_core_drgs.shared.drgs[*].id)
  osn       = data.oci_core_services.all.services[0]
  router_ip = cidrhost(cidrsubnet(var.hub_cidr, 8, 0), 10)
}

data "oci_core_drgs" "shared" {
  compartment_id = var.compartment_ocid
  filter {
    name   = "display_name"
    values = ["oci-net-shared-drg"]
  }
}

data "oci_core_services" "all" {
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

# ---------- 3.1 Hub VCN ----------
resource "oci_core_vcn" "hub" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-hub"
  cidr_blocks    = [var.hub_cidr]
  dns_label      = "hub"
  freeform_tags  = local.tags
}

resource "oci_core_nat_gateway" "hub" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-net-hub-nat"
  route_table_id = oci_core_route_table.hub_nat_return.id
  freeform_tags  = local.tags
}

resource "oci_core_internet_gateway" "hub" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-net-hub-igw"
  enabled        = true
  freeform_tags  = local.tags
}

resource "oci_core_service_gateway" "hub" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-net-hub-sgw"
  services {
    service_id = local.osn.id
  }
  freeform_tags = local.tags
}

# Private IP OCID of whatever is the next hop (router VM or firewall).
data "oci_core_private_ips" "next_hop" {
  ip_address = var.next_hop_ip
  subnet_id  = oci_core_subnet.hub_fw.id
  depends_on = [oci_core_instance.router]
}

locals {
  next_hop_id = one(data.oci_core_private_ips.next_hop.private_ips[*].id)
}

# Hub subnets: internet via NAT (spoke IPs are private, so an IGW can't serve them: review X3),
# spokes back via the DRG.
resource "oci_core_route_table" "hub_fw" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-net-hub-fw-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.hub.id
    description       = "Inspected spoke traffic out to the internet"
  }
  route_rules {
    destination       = local.osn.cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.hub.id
  }
  dynamic "route_rules" {
    for_each = concat(values(var.spokes), var.extra_hub_to_drg_cidrs)
    content {
      destination       = route_rules.value
      destination_type  = "CIDR_BLOCK"
      network_entity_id = local.drg_id
      description       = "Back to the DRG"
    }
  }
  freeform_tags = local.tags
}

# Ingress table on the hub's DRG attachment: everything arriving from a spoke goes to the next hop.
resource "oci_core_route_table" "hub_ingress" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-net-hub-drg-ingress-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = local.next_hop_id
    description       = "Spoke traffic to the inspection point"
  }
  freeform_tags = local.tags
}

# Return traffic from the internet comes back through the NAT gateway: send it through the
# same next hop so the session is symmetric.
resource "oci_core_route_table" "hub_nat_return" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-net-hub-nat-return-rt"
  dynamic "route_rules" {
    for_each = var.spokes
    content {
      destination       = route_rules.value
      destination_type  = "CIDR_BLOCK"
      network_entity_id = local.next_hop_id
      description       = "Return traffic for spoke-${route_rules.key} through the inspection point"
    }
  }
  freeform_tags = local.tags
}

resource "oci_core_security_list" "hub" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.hub.id
  display_name   = "oci-net-hub-sl"
  ingress_security_rules {
    protocol = "all"
    source   = "10.0.0.0/8"
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
  freeform_tags = local.tags
}

resource "oci_core_subnet" "hub_fw" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.hub.id
  display_name               = "oci-net-hub-fw-subnet"
  cidr_block                 = cidrsubnet(var.hub_cidr, 8, 0)
  dns_label                  = "fw"
  prohibit_public_ip_on_vnic = true
  security_list_ids          = [oci_core_security_list.hub.id]
  freeform_tags              = local.tags
  # The route table is attached below, after the next hop exists. Attaching it here would make
  # a dependency loop: subnet > route table > NAT > NAT return table > next hop > subnet.
  lifecycle {
    ignore_changes = [route_table_id]
  }
}

resource "oci_core_route_table_attachment" "hub_fw" {
  subnet_id      = oci_core_subnet.hub_fw.id
  route_table_id = oci_core_route_table.hub_fw.id
}

resource "oci_core_subnet" "hub_shared" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.hub.id
  display_name               = "oci-net-hub-shared-subnet"
  cidr_block                 = cidrsubnet(var.hub_cidr, 8, 1)
  dns_label                  = "shared"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.hub_fw.id
  security_list_ids          = [oci_core_security_list.hub.id]
  freeform_tags              = local.tags
}

# The forwarding VM: a stand-in inspection point until OCI-NET.04 adds the Network Firewall.
resource "oci_core_instance" "router" {
  count               = var.deploy_router_vm ? 1 : 0
  compartment_id      = var.compartment_ocid
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[var.ad_index].name
  display_name        = "oci-net-hub-router"
  shape               = var.instance_shape
  dynamic "shape_config" {
    for_each = can(regex("Flex", var.instance_shape)) ? [1] : []
    content {
      ocpus         = var.instance_ocpus
      memory_in_gbs = var.instance_memory_gbs
    }
  }
  create_vnic_details {
    subnet_id              = oci_core_subnet.hub_fw.id
    private_ip             = local.router_ip
    assign_public_ip       = false
    skip_source_dest_check = true # required to forward traffic that isn't addressed to it
  }
  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ol9.images[0].id
  }
  metadata = {
    user_data = base64encode(<<-EOT
      #!/bin/bash
      echo 'net.ipv4.ip_forward=1' > /etc/sysctl.d/99-router.conf
      sysctl -p /etc/sysctl.d/99-router.conf
      systemctl disable --now firewalld
    EOT
    )
  }
  freeform_tags = local.tags
}

resource "oci_core_drg_attachment" "hub" {
  drg_id             = local.drg_id
  display_name       = "hub-attach"
  drg_route_table_id = oci_core_drg_route_table.from_hub.id
  network_details {
    id             = oci_core_vcn.hub.id
    type           = "VCN"
    route_table_id = oci_core_route_table.hub_ingress.id
  }
  freeform_tags = local.tags
}

# ---------- 3.2 Spokes: one route only, everything to the DRG ----------
resource "oci_core_vcn" "spoke" {
  for_each       = var.spokes
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-spoke-${each.key}"
  cidr_blocks    = [each.value]
  dns_label      = "spoke${each.key}"
  freeform_tags  = local.tags
}

resource "oci_core_route_table" "spoke" {
  for_each       = var.spokes
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.spoke[each.key].id
  display_name   = "oci-net-spoke-${each.key}-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = local.drg_id
    description       = "The only exit: through the hub"
  }
  freeform_tags = local.tags
}

resource "oci_core_security_list" "spoke" {
  for_each       = var.spokes
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.spoke[each.key].id
  display_name   = "oci-net-spoke-${each.key}-sl"
  ingress_security_rules {
    protocol    = "6"
    source      = "10.0.0.0/8"
    description = "App port from inside the estate"
    tcp_options {
      min = 8080
      max = 8080
    }
  }
  ingress_security_rules {
    protocol = "1"
    source   = "10.0.0.0/8"
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
  freeform_tags = local.tags
}

resource "oci_core_subnet" "spoke_app" {
  for_each                   = var.spokes
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.spoke[each.key].id
  display_name               = "oci-net-spoke-${each.key}-app"
  cidr_block                 = cidrsubnet(each.value, 8, 0)
  dns_label                  = "app"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.spoke[each.key].id
  security_list_ids          = [oci_core_security_list.spoke[each.key].id]
  freeform_tags              = local.tags
}

resource "oci_core_drg_attachment" "spoke" {
  for_each           = var.spokes
  drg_id             = local.drg_id
  display_name       = "spoke-${each.key}-attach"
  drg_route_table_id = oci_core_drg_route_table.from_spokes.id
  network_details {
    id   = oci_core_vcn.spoke[each.key].id
    type = "VCN"
  }
  freeform_tags = local.tags
}

# ---------- 3.3 DRG route tables: the transitive routing engine ----------
resource "oci_core_drg_route_table" "from_spokes" {
  drg_id        = local.drg_id
  display_name  = "oci-net-drg-rt-from-spokes"
  freeform_tags = local.tags
}

resource "oci_core_drg_route_table_route_rule" "spokes_to_hub" {
  drg_route_table_id         = oci_core_drg_route_table.from_spokes.id
  destination                = "0.0.0.0/0"
  destination_type           = "CIDR_BLOCK"
  next_hop_drg_attachment_id = oci_core_drg_attachment.hub.id
}

resource "oci_core_drg_route_table" "from_hub" {
  drg_id        = local.drg_id
  display_name  = "oci-net-drg-rt-from-hub"
  freeform_tags = local.tags
}

# Rules are separate resources so OCI-NET.07 can add its own (10.200.0.0/16 to the RPC).
resource "oci_core_drg_route_table_route_rule" "hub_to_spoke" {
  for_each                   = var.spokes
  drg_route_table_id         = oci_core_drg_route_table.from_hub.id
  destination                = each.value
  destination_type           = "CIDR_BLOCK"
  next_hop_drg_attachment_id = oci_core_drg_attachment.spoke[each.key].id
}

# ---------- Test instances (optional) ----------
resource "oci_core_instance" "test" {
  for_each            = var.enable_test_instances ? var.spokes : {}
  compartment_id      = var.compartment_ocid
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[var.ad_index].name
  display_name        = "oci-net-spoke-${each.key}-test"
  shape               = var.instance_shape
  dynamic "shape_config" {
    for_each = can(regex("Flex", var.instance_shape)) ? [1] : []
    content {
      ocpus         = var.instance_ocpus
      memory_in_gbs = var.instance_memory_gbs
    }
  }
  create_vnic_details {
    subnet_id        = oci_core_subnet.spoke_app[each.key].id
    private_ip       = cidrhost(cidrsubnet(each.value, 8, 0), 10)
    assign_public_ip = false
  }
  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ol9.images[0].id
  }
  metadata = {
    user_data = base64encode(file("${path.module}/app-cloud-init.sh"))
  }
  freeform_tags = local.tags
}

# ---------- Saved Path Analyzer tests (STEP 23, corrected expectations) ----------
resource "oci_vn_monitoring_path_analyzer_test" "a_to_b" {
  compartment_id = var.compartment_ocid
  display_name   = "spoke-a to spoke-b tcp 8080 (expect: via hub next hop)"
  protocol       = 6
  source_endpoint {
    type    = "IP_ADDRESS"
    address = cidrhost(cidrsubnet(var.spokes["a"], 8, 0), 10)
  }
  destination_endpoint {
    type    = "IP_ADDRESS"
    address = cidrhost(cidrsubnet(var.spokes["b"], 8, 0), 10)
  }
  protocol_parameters {
    type             = "TCP"
    destination_port = 8080
  }
  query_options {
    is_bi_directional_analysis = true
  }
  freeform_tags = local.tags
}

resource "oci_vn_monitoring_path_analyzer_test" "a_to_internet" {
  compartment_id = var.compartment_ocid
  display_name   = "spoke-a to internet tcp 443 (expect: hub next hop then NAT)"
  protocol       = 6
  source_endpoint {
    type    = "IP_ADDRESS"
    address = cidrhost(cidrsubnet(var.spokes["a"], 8, 0), 10)
  }
  destination_endpoint {
    type    = "IP_ADDRESS"
    address = "8.8.8.8"
  }
  protocol_parameters {
    type             = "TCP"
    destination_port = 443
  }
  freeform_tags = local.tags
}

output "next_hop" {
  value = { ip = var.next_hop_ip, private_ip_id = local.next_hop_id }
}

output "path_analyzer_tests" {
  value = [oci_vn_monitoring_path_analyzer_test.a_to_b.id, oci_vn_monitoring_path_analyzer_test.a_to_internet.id]
}

output "hub_fw_subnet_id" {
  value = oci_core_subnet.hub_fw.id
}
