variable "compartment_ocid" {
  type        = string
  description = "Your network compartment. Every network-portfolio resource goes here."
}

variable "prod_vcn_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "nonprod_vcn_cidr" {
  type    = string
  default = "10.1.0.0/16"
}

# Turned on in OCI-NET.02: VCN route tables never learn BGP routes, so the on-prem
# route to the DRG must be added here explicitly.
variable "route_onprem_via_drg" {
  type    = bool
  default = false
}

variable "onprem_cidr" {
  type    = string
  default = "192.168.0.0/16"
}

# Set in OCI-NET.04 after the ZPR namespace exists, for example "prod".
# Every ZPR statement starts "in oci-net-tiers.vcn:prod VCN ...".
variable "zpr_vcn_value" {
  type    = string
  default = ""
}

variable "zpr_mode" {
  type        = string
  default     = "enforce"
  description = "enforce or audit."
}
