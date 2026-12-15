variable "compartment_ocid" {
  type = string
}

variable "dr_region" {
  type        = string
  default     = "eu-frankfurt-1"
  description = "Must be subscribed (Governance > Region management). Free Tier accounts only have the home region."
}

variable "dr_hub_cidr" {
  type    = string
  default = "10.200.0.0/16"
}

variable "primary_spoke_cidrs" {
  type    = list(string)
  default = ["10.20.0.0/16", "10.21.0.0/16"]
}

locals {
  tags        = { Project = "oci-net-portfolio", Lab = "OCI-NET.07" }
  drg_id      = one(data.oci_core_drgs.shared.drgs[*].id)
  from_hub_id = one(data.oci_core_drg_route_tables.from_hub.drg_route_tables[*].id)
  hub_att_id  = one(data.oci_core_drg_attachments.hub.drg_attachments[*].id)
  dr_osn      = data.oci_core_services.dr.services[0]
}

# ---------- Primary-region lookups (OCI-NET.01 and .03) ----------
data "oci_core_drgs" "shared" {
  compartment_id = var.compartment_ocid
  filter {
    name   = "display_name"
    values = ["oci-net-shared-drg"]
  }
}

data "oci_core_drg_route_tables" "from_hub" {
  drg_id       = local.drg_id
  display_name = "oci-net-drg-rt-from-hub"
}

data "oci_core_drg_attachments" "hub" {
  compartment_id = var.compartment_ocid
  drg_id         = local.drg_id
  display_name   = "hub-attach"
}

data "oci_core_services" "dr" {
  provider = oci.dr
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

# ======================= 7.1 DR region hub =======================
resource "oci_core_vcn" "dr_hub" {
  provider       = oci.dr
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-dr-hub"
  cidr_blocks    = [var.dr_hub_cidr]
  dns_label      = "drhub"
  freeform_tags  = local.tags
}

resource "oci_core_nat_gateway" "dr" {
  provider       = oci.dr
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.dr_hub.id
  display_name   = "oci-net-dr-hub-nat"
  freeform_tags  = local.tags
}

resource "oci_core_service_gateway" "dr" {
  provider       = oci.dr
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.dr_hub.id
  display_name   = "oci-net-dr-hub-sgw"
  services {
    service_id = local.dr_osn.id
  }
  freeform_tags = local.tags
}

resource "oci_core_drg" "dr" {
  provider       = oci.dr
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-dr-drg"
  freeform_tags  = local.tags
}

# Fixed (review N17): the DR VCN needs a route back to the primary ranges.
resource "oci_core_route_table" "dr_fw" {
  provider       = oci.dr
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.dr_hub.id
  display_name   = "oci-net-dr-hub-fw-rt"
  route_rules {
    destination       = "10.0.0.0/8"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_drg.dr.id
    description       = "Primary region over the RPC (the local 10.200/16 is more specific)"
  }
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.dr.id
  }
  route_rules {
    destination       = local.dr_osn.cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.dr.id
  }
  freeform_tags = local.tags
}

resource "oci_core_security_list" "dr" {
  provider       = oci.dr
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.dr_hub.id
  display_name   = "oci-net-dr-hub-sl"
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

resource "oci_core_subnet" "dr_fw" {
  provider                   = oci.dr
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.dr_hub.id
  display_name               = "oci-net-dr-hub-fw"
  cidr_block                 = cidrsubnet(var.dr_hub_cidr, 8, 0)
  dns_label                  = "fw"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.dr_fw.id
  security_list_ids          = [oci_core_security_list.dr.id]
  freeform_tags              = local.tags
}

# ======================= 7.2 Remote Peering Connection =======================
resource "oci_core_remote_peering_connection" "dr" {
  provider       = oci.dr
  compartment_id = var.compartment_ocid
  drg_id         = oci_core_drg.dr.id
  display_name   = "oci-net-rpc-dr"
  freeform_tags  = local.tags
}

# The requestor side names its peer; both show PEERED in 2-5 minutes.
resource "oci_core_remote_peering_connection" "primary" {
  compartment_id   = var.compartment_ocid
  drg_id           = local.drg_id
  display_name     = "oci-net-rpc-primary"
  peer_id          = oci_core_remote_peering_connection.dr.id
  peer_region_name = var.dr_region
  freeform_tags    = local.tags
}

# DR side: DR VCN traffic for the primary goes to the RPC.
resource "oci_core_drg_route_table" "dr_from_vcn" {
  provider      = oci.dr
  drg_id        = oci_core_drg.dr.id
  display_name  = "oci-net-dr-drg-rt-from-vcn"
  freeform_tags = local.tags
}

data "oci_core_drg_attachments" "dr_rpc" {
  provider        = oci.dr
  compartment_id  = var.compartment_ocid
  drg_id          = oci_core_drg.dr.id
  attachment_type = "REMOTE_PEERING_CONNECTION"
  network_id      = oci_core_remote_peering_connection.dr.id
  depends_on      = [oci_core_remote_peering_connection.primary]
}

resource "oci_core_drg_route_table_route_rule" "dr_to_primary" {
  provider                   = oci.dr
  drg_route_table_id         = oci_core_drg_route_table.dr_from_vcn.id
  destination                = "10.0.0.0/8"
  destination_type           = "CIDR_BLOCK"
  next_hop_drg_attachment_id = one(data.oci_core_drg_attachments.dr_rpc.drg_attachments[*].id)
}

resource "oci_core_drg_attachment" "dr_hub" {
  provider           = oci.dr
  drg_id             = oci_core_drg.dr.id
  display_name       = "dr-hub-attach"
  drg_route_table_id = oci_core_drg_route_table.dr_from_vcn.id
  network_details {
    id   = oci_core_vcn.dr_hub.id
    type = "VCN"
  }
  freeform_tags = local.tags
}

# Primary side: the hub sends 10.200/16 to the RPC (rule added to OCI-NET.03's table) ...
data "oci_core_drg_attachments" "primary_rpc" {
  compartment_id  = var.compartment_ocid
  drg_id          = local.drg_id
  attachment_type = "REMOTE_PEERING_CONNECTION"
  network_id      = oci_core_remote_peering_connection.primary.id
}

locals {
  primary_rpc_att_id = one(data.oci_core_drg_attachments.primary_rpc.drg_attachments[*].id)
}

resource "oci_core_drg_route_table_route_rule" "hub_to_dr" {
  drg_route_table_id         = local.from_hub_id
  destination                = var.dr_hub_cidr
  destination_type           = "CIDR_BLOCK"
  next_hop_drg_attachment_id = local.primary_rpc_att_id
}

# ... and traffic arriving from DR goes through the hub's inspection point, not straight to a
# spoke, so both directions of a session cross the same firewall.
resource "oci_core_drg_route_table" "from_rpc" {
  drg_id        = local.drg_id
  display_name  = "oci-net-drg-rt-from-rpc"
  freeform_tags = local.tags
}

resource "oci_core_drg_route_table_route_rule" "rpc_to_hub" {
  for_each                   = toset(var.primary_spoke_cidrs)
  drg_route_table_id         = oci_core_drg_route_table.from_rpc.id
  destination                = each.value
  destination_type           = "CIDR_BLOCK"
  next_hop_drg_attachment_id = local.hub_att_id
}

resource "oci_core_drg_attachment_management" "primary_rpc" {
  attachment_type    = "REMOTE_PEERING_CONNECTION"
  compartment_id     = var.compartment_ocid
  drg_id             = local.drg_id
  network_id         = oci_core_remote_peering_connection.primary.id
  display_name       = "rpc-to-dr"
  drg_route_table_id = oci_core_drg_route_table.from_rpc.id
}

resource "oci_vn_monitoring_path_analyzer_test" "to_dr" {
  compartment_id = var.compartment_ocid
  display_name   = "spoke-a to DR hub tcp 8080 (expect: hub next hop > DRG > RPC)"
  protocol       = 6
  source_endpoint {
    type    = "IP_ADDRESS"
    address = "10.20.0.10"
  }
  destination_endpoint {
    type    = "IP_ADDRESS"
    address = cidrhost(cidrsubnet(var.dr_hub_cidr, 8, 0), 10)
  }
  protocol_parameters {
    type             = "TCP"
    destination_port = 8080
  }
  freeform_tags = local.tags
}

output "rpc_status_hint" {
  value = "Both RPCs should show PEERED: Networking > DRGs > oci-net-shared-drg > Remote peering connection attachments."
}

output "next_steps" {
  value = [
    "Re-apply OCI-NET.03 with extra_hub_to_drg_cidrs = [\"${var.dr_hub_cidr}\"] so the hub sends DR traffic back to the DRG.",
    "Re-apply OCI-NET.05 with secondary_answer_ip = <DR load balancer IP> once one exists; until then the placeholder stays.",
  ]
}
