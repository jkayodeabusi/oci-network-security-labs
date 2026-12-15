variable "home_region" {
  type        = string
  description = "Your tenancy's home region. IAM objects (compartments, groups, policies, tags, security attributes) are created there."
}

provider "oci" {
  alias               = "home"
  region              = var.home_region
  config_file_profile = var.config_file_profile
}
