locals {
  tags = { Project = "oci-net-portfolio", Lab = "OCI-NET.01" }

  # Every OCI service in this region, reached through the Service Gateway.
  osn = data.oci_core_services.all.services[0]

  zpr_vcn_attrs = var.zpr_vcn_value == "" ? {} : {
    "oci-net-tiers.vcn.value" = var.zpr_vcn_value
    "oci-net-tiers.vcn.mode"  = var.zpr_mode
  }
}

data "oci_core_services" "all" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

# ---------- 1.1 Shared DRG: one per region for VCNs, VPN and FastConnect ----------
resource "oci_core_drg" "shared" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-shared-drg"
  freeform_tags  = local.tags
}

# ---------- 1.2 Production VCN ----------
resource "oci_core_vcn" "prod" {
  compartment_id      = var.compartment_ocid
  display_name        = "oci-net-prod-vcn"
  cidr_blocks         = [var.prod_vcn_cidr]
  dns_label           = "prod"
  security_attributes = local.zpr_vcn_attrs
  freeform_tags       = local.tags
}

resource "oci_core_internet_gateway" "prod" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-igw"
  enabled        = true
  freeform_tags  = local.tags
}

resource "oci_core_nat_gateway" "prod" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-nat"
  block_traffic  = false
  freeform_tags  = local.tags
}

resource "oci_core_service_gateway" "prod" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-sgw"
  services {
    service_id = local.osn.id
  }
  freeform_tags = local.tags
}

resource "oci_core_route_table" "prod_public" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-public-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.prod.id
    description       = "Web/DMZ to the internet"
  }
  freeform_tags = local.tags
}

resource "oci_core_route_table" "prod_private" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-private-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.prod.id
    description       = "App outbound via NAT only"
  }
  route_rules {
    destination       = local.osn.cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.prod.id
    description       = "OCI APIs without internet"
  }
  dynamic "route_rules" {
    for_each = var.route_onprem_via_drg ? [1] : []
    content {
      destination       = var.onprem_cidr
      destination_type  = "CIDR_BLOCK"
      network_entity_id = oci_core_drg.shared.id
      description       = "On-prem network via VPN/FastConnect (OCI-NET.02)"
    }
  }
  freeform_tags = local.tags
}

# No 0.0.0.0/0: the DB tier can't reach or be reached from the internet, even with a public IP.
resource "oci_core_route_table" "prod_isolated" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-isolated-rt"
  route_rules {
    destination       = local.osn.cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.prod.id
    description       = "DB only reaches OCI services"
  }
  freeform_tags = local.tags
}

# Fixed (review X6): the default security list allows SSH from 0.0.0.0/0. Every subnet gets
# an explicit list instead. NSGs do the per-tier work; these lists only add ICMP.
resource "oci_core_security_list" "prod_web" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-web-sl"
  ingress_security_rules {
    protocol    = "6"
    source      = "0.0.0.0/0"
    description = "HTTPS from the internet"
    tcp_options {
      min = 443
      max = 443
    }
  }
  ingress_security_rules {
    protocol    = "6"
    source      = "0.0.0.0/0"
    description = "HTTP, redirected to HTTPS by the load balancer"
    tcp_options {
      min = 80
      max = 80
    }
  }
  ingress_security_rules {
    protocol    = "1"
    source      = "10.0.0.0/8"
    description = "Internal ping for diagnostics"
    icmp_options {
      type = 8
    }
  }
  ingress_security_rules {
    protocol    = "1"
    source      = "0.0.0.0/0"
    description = "Path MTU discovery"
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

resource "oci_core_security_list" "prod_private" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-private-sl"
  # Security lists and NSGs are a union: a packet passes if EITHER allows it. An "all from
  # 10.0.0.0/8" rule here would let web reach db whatever the NSGs say, so the list only
  # carries ICMP and every port opening lives in an NSG.
  ingress_security_rules {
    protocol    = "1"
    source      = "10.0.0.0/8"
    description = "Internal ping for diagnostics"
    icmp_options {
      type = 8
    }
  }
  ingress_security_rules {
    protocol    = "1"
    source      = "0.0.0.0/0"
    description = "Path MTU discovery"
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

resource "oci_core_subnet" "prod_web" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.prod.id
  display_name               = "oci-net-prod-web"
  cidr_block                 = cidrsubnet(var.prod_vcn_cidr, 8, 0)
  dns_label                  = "web"
  prohibit_public_ip_on_vnic = false
  route_table_id             = oci_core_route_table.prod_public.id
  security_list_ids          = [oci_core_security_list.prod_web.id]
  freeform_tags              = local.tags
}

resource "oci_core_subnet" "prod_app" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.prod.id
  display_name               = "oci-net-prod-app"
  cidr_block                 = cidrsubnet(var.prod_vcn_cidr, 8, 1)
  dns_label                  = "app"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.prod_private.id
  security_list_ids          = [oci_core_security_list.prod_private.id]
  freeform_tags              = local.tags
}

resource "oci_core_subnet" "prod_db" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.prod.id
  display_name               = "oci-net-prod-db"
  cidr_block                 = cidrsubnet(var.prod_vcn_cidr, 8, 2)
  dns_label                  = "db"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.prod_isolated.id
  security_list_ids          = [oci_core_security_list.prod_private.id]
  freeform_tags              = local.tags
}

# Prod and non-prod share the DRG but must not route to each other. Their attachments use a
# DRG route table that imports routes ONLY from IPSec tunnels and FastConnect, so each VCN
# learns on-prem and nothing else. (The DRG's default table would import every VCN.)
resource "oci_core_drg_route_distribution" "onprem_only" {
  drg_id            = oci_core_drg.shared.id
  distribution_type = "IMPORT"
  display_name      = "oci-net-import-onprem-only"
}

resource "oci_core_drg_route_distribution_statement" "onprem_only" {
  for_each                  = { IPSEC_TUNNEL = 1, VIRTUAL_CIRCUIT = 2 }
  drg_route_distribution_id = oci_core_drg_route_distribution.onprem_only.id
  action                    = "ACCEPT"
  priority                  = each.value
  match_criteria {
    match_type      = "DRG_ATTACHMENT_TYPE"
    attachment_type = each.key
  }
}

resource "oci_core_drg_route_table" "isolated_vcns" {
  drg_id                           = oci_core_drg.shared.id
  display_name                     = "oci-net-drg-rt-isolated-vcns"
  import_drg_route_distribution_id = oci_core_drg_route_distribution.onprem_only.id
  freeform_tags                    = local.tags
}

resource "oci_core_drg_attachment" "prod" {
  drg_id             = oci_core_drg.shared.id
  display_name       = "prod-vcn-attach"
  drg_route_table_id = oci_core_drg_route_table.isolated_vcns.id
  network_details {
    id   = oci_core_vcn.prod.id
    type = "VCN"
  }
  freeform_tags = local.tags
}

# ---------- 1.3 Non-production VCN: everything private, no internet gateway ----------
resource "oci_core_vcn" "nonprod" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-nonprod-vcn"
  cidr_blocks    = [var.nonprod_vcn_cidr]
  dns_label      = "nonprod"
  freeform_tags  = local.tags
}

resource "oci_core_nat_gateway" "nonprod" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.nonprod.id
  display_name   = "oci-net-nonprod-nat"
  block_traffic  = false
  freeform_tags  = local.tags
}

resource "oci_core_service_gateway" "nonprod" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.nonprod.id
  display_name   = "oci-net-nonprod-sgw"
  services {
    service_id = local.osn.id
  }
  freeform_tags = local.tags
}

resource "oci_core_route_table" "nonprod_private" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.nonprod.id
  display_name   = "oci-net-nonprod-private-rt"
  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_nat_gateway.nonprod.id
  }
  route_rules {
    destination       = local.osn.cidr_block
    destination_type  = "SERVICE_CIDR_BLOCK"
    network_entity_id = oci_core_service_gateway.nonprod.id
  }
  dynamic "route_rules" {
    for_each = var.route_onprem_via_drg ? [1] : []
    content {
      destination       = var.onprem_cidr
      destination_type  = "CIDR_BLOCK"
      network_entity_id = oci_core_drg.shared.id
      description       = "On-prem network via VPN/FastConnect (OCI-NET.02)"
    }
  }
  freeform_tags = local.tags
}

resource "oci_core_security_list" "nonprod_private" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.nonprod.id
  display_name   = "oci-net-nonprod-private-sl"
  ingress_security_rules {
    protocol = "all"
    source   = "10.0.0.0/8"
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

resource "oci_core_subnet" "nonprod_app" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.nonprod.id
  display_name               = "oci-net-nonprod-app"
  cidr_block                 = cidrsubnet(var.nonprod_vcn_cidr, 8, 1)
  dns_label                  = "app"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.nonprod_private.id
  security_list_ids          = [oci_core_security_list.nonprod_private.id]
  freeform_tags              = local.tags
}

resource "oci_core_subnet" "nonprod_db" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.nonprod.id
  display_name               = "oci-net-nonprod-db"
  cidr_block                 = cidrsubnet(var.nonprod_vcn_cidr, 8, 2)
  dns_label                  = "db"
  prohibit_public_ip_on_vnic = true
  route_table_id             = oci_core_route_table.nonprod_private.id
  security_list_ids          = [oci_core_security_list.nonprod_private.id]
  freeform_tags              = local.tags
}

resource "oci_core_drg_attachment" "nonprod" {
  drg_id             = oci_core_drg.shared.id
  display_name       = "nonprod-vcn-attach"
  drg_route_table_id = oci_core_drg_route_table.isolated_vcns.id
  network_details {
    id   = oci_core_vcn.nonprod.id
    type = "VCN"
  }
  freeform_tags = local.tags
}

# ---------- 1.4 NSGs: NSG-to-NSG micro-segmentation ----------
resource "oci_core_network_security_group" "web" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-nsg-web"
  freeform_tags  = local.tags
}

resource "oci_core_network_security_group" "app" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-nsg-app"
  freeform_tags  = local.tags
}

resource "oci_core_network_security_group" "db" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.prod.id
  display_name   = "oci-net-prod-nsg-db"
  freeform_tags  = local.tags
}

resource "oci_core_network_security_group_security_rule" "web_443" {
  network_security_group_id = oci_core_network_security_group.web.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "CIDR_BLOCK"
  source                    = "0.0.0.0/0"
  description               = "HTTPS from internet"
  tcp_options {
    destination_port_range {
      min = 443
      max = 443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "web_80" {
  network_security_group_id = oci_core_network_security_group.web.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "CIDR_BLOCK"
  source                    = "0.0.0.0/0"
  description               = "HTTP redirect to HTTPS"
  tcp_options {
    destination_port_range {
      min = 80
      max = 80
    }
  }
}

resource "oci_core_network_security_group_security_rule" "app_from_web" {
  network_security_group_id = oci_core_network_security_group.app.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = oci_core_network_security_group.web.id
  description               = "App accepts only from web NSG"
  tcp_options {
    destination_port_range {
      min = 8080
      max = 8080
    }
  }
}

resource "oci_core_network_security_group_security_rule" "app_from_onprem" {
  count                     = var.route_onprem_via_drg ? 1 : 0
  network_security_group_id = oci_core_network_security_group.app.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "CIDR_BLOCK"
  source                    = var.onprem_cidr
  description               = "On-prem users reach the app tier over VPN/FastConnect (OCI-NET.02)"
  tcp_options {
    destination_port_range {
      min = 8080
      max = 8080
    }
  }
}

resource "oci_core_network_security_group_security_rule" "db_from_app" {
  network_security_group_id = oci_core_network_security_group.db.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = oci_core_network_security_group.app.id
  description               = "Oracle DB accepts only from app NSG"
  tcp_options {
    destination_port_range {
      min = 1521
      max = 1522
    }
  }
}

resource "oci_core_network_security_group_security_rule" "egress_all" {
  for_each = {
    web = oci_core_network_security_group.web.id
    app = oci_core_network_security_group.app.id
    db  = oci_core_network_security_group.db.id
  }
  network_security_group_id = each.value
  direction                 = "EGRESS"
  protocol                  = "all"
  destination_type          = "CIDR_BLOCK"
  destination               = "0.0.0.0/0"
}
