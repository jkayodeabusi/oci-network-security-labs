variable "compartment_ocid" {
  type = string
}

variable "cpe_ip_address" {
  type        = string
  default     = "203.0.113.1"
  description = "Public IP of your on-prem router. 203.0.113.1 is a documentation address: the objects build, but the tunnels stay DOWN."
}

variable "cpe_vendor" {
  type    = string
  default = "Cisco"
}

variable "cpe_platform_regex" {
  type        = string
  default     = "ASA"
  description = "Regex on the CPE platform/software string; picks which vendor config OCI generates."
}

variable "customer_bgp_asn" {
  type    = string
  default = "65000"
}

variable "tunnel_bgp" {
  description = "BGP peering /30s that exist only inside each tunnel. Must not overlap any VCN, on-prem or DRG-attached range."
  type = list(object({
    oracle   = string
    customer = string
  }))
  default = [
    { oracle = "10.10.0.1/30", customer = "10.10.0.2/30" },
    { oracle = "10.10.0.5/30", customer = "10.10.0.6/30" },
  ]
}

variable "shared_secret" {
  type        = string
  default     = null
  sensitive   = true
  description = "Pre-shared key for both tunnels. Leave null and OCI generates one per tunnel (read it in the console). Either way it is in the Terraform state: protect the state."
}

variable "enable_fastconnect" {
  type        = bool
  default     = false
  description = "Create a FastConnect Partner private virtual circuit (stays PENDING_PROVIDER until a real carrier provisions it)."
}

variable "fastconnect_provider_regex" {
  type    = string
  default = "Megaport"
}

variable "fastconnect_bandwidth" {
  type    = string
  default = "1 Gbps"
}

variable "fastconnect_layer2_bgp" {
  type        = bool
  default     = false
  description = "Set BGP peering IPs: only for Layer 2 providers. Layer 3 providers manage BGP themselves, and the provider (not you) picks the VLAN."
}

locals {
  tags   = { Project = "oci-net-portfolio", Lab = "OCI-NET.02" }
  drg_id = one(data.oci_core_drgs.shared.drgs[*].id)

  cpe_shape_id = one([
    for s in data.oci_core_cpe_device_shapes.all.cpe_device_shapes : s.cpe_device_shape_id
    if lower(s.cpe_device_info[0].vendor) == lower(var.cpe_vendor) && can(regex(var.cpe_platform_regex, s.cpe_device_info[0].platform_software_version))
  ])
  tunnels = data.oci_core_ipsec_connection_tunnels.vpn.ip_sec_connection_tunnels
}

# Built by OCI-NET.01.
data "oci_core_drgs" "shared" {
  compartment_id = var.compartment_ocid
  filter {
    name   = "display_name"
    values = ["oci-net-shared-drg"]
  }
}

data "oci_core_cpe_device_shapes" "all" {}

# ---------- 2.1 CPE + IPSec with two BGP tunnels ----------
resource "oci_core_cpe" "onprem" {
  compartment_id      = var.compartment_ocid
  display_name        = "oci-net-onprem-cpe"
  ip_address          = var.cpe_ip_address
  cpe_device_shape_id = local.cpe_shape_id
  freeform_tags       = local.tags
}

resource "oci_core_ipsec" "vpn" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-ipsec-vpn"
  cpe_id         = oci_core_cpe.onprem.id
  drg_id         = local.drg_id
  static_routes  = [] # BGP: routes are exchanged dynamically
  freeform_tags  = local.tags
}

data "oci_core_ipsec_connection_tunnels" "vpn" {
  ipsec_id = oci_core_ipsec.vpn.id
}

resource "oci_core_ipsec_connection_tunnel_management" "tunnel" {
  count         = 2
  ipsec_id      = oci_core_ipsec.vpn.id
  tunnel_id     = local.tunnels[count.index].id
  display_name  = "oci-net-ipsec-tunnel-${count.index + 1}"
  routing       = "BGP"
  ike_version   = "V2"
  shared_secret = var.shared_secret
  bgp_session_info {
    customer_bgp_asn      = var.customer_bgp_asn
    customer_interface_ip = var.tunnel_bgp[count.index].customer
    oracle_interface_ip   = var.tunnel_bgp[count.index].oracle
  }
}

# ---------- 2.2 FastConnect (optional) ----------
data "oci_core_fast_connect_provider_services" "all" {
  count          = var.enable_fastconnect ? 1 : 0
  compartment_id = var.compartment_ocid
}

locals {
  fc_provider_id = var.enable_fastconnect ? one([
    for p in data.oci_core_fast_connect_provider_services.all[0].fast_connect_provider_services : p.id
    if can(regex(var.fastconnect_provider_regex, p.provider_name)) && contains(p.supported_virtual_circuit_types, "PRIVATE")
  ]) : null
}

resource "oci_core_virtual_circuit" "primary" {
  count                = var.enable_fastconnect ? 1 : 0
  compartment_id       = var.compartment_ocid
  display_name         = "oci-net-fastconnect-primary"
  type                 = "PRIVATE"
  bandwidth_shape_name = var.fastconnect_bandwidth
  gateway_id           = local.drg_id
  provider_service_id  = local.fc_provider_id
  customer_asn         = var.customer_bgp_asn

  dynamic "cross_connect_mappings" {
    for_each = var.fastconnect_layer2_bgp ? [1] : []
    content {
      customer_bgp_peering_ip = "172.16.0.2/30"
      oracle_bgp_peering_ip   = "172.16.0.1/30"
    }
  }
  freeform_tags = local.tags
}

output "oracle_vpn_headend_ips" {
  description = "Give these to the on-prem team with the CPE configuration (Console: CPE > View CPE configuration)."
  value       = [for t in local.tunnels : t.vpn_ip]
}

output "next_step" {
  value = "Re-apply OCI-NET.01 with route_onprem_via_drg = true so the VCN route tables send the on-prem range to the DRG."
}

output "fastconnect_service_key_hint" {
  value = var.enable_fastconnect ? "Give the virtual circuit OCID to your provider; it stays PENDING_PROVIDER until they provision it." : "FastConnect not enabled."
}
