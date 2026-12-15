# Resource Manager fills tenancy_ocid, region and compartment_ocid automatically.
variable "tenancy_ocid" {
  type        = string
  description = "Tenancy OCID."
}

variable "region" {
  type        = string
  description = "Region to build in, for example uk-london-1."
}

variable "config_file_profile" {
  type        = string
  default     = null
  description = "Profile in ~/.oci/config when running from the CLI. Leave null in Resource Manager."
}
