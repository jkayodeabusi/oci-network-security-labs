terraform {
  # Resource Manager runs Terraform 1.5.x, so nothing here needs a newer version.
  required_version = ">= 1.5.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 7.0.0"
    }
  }
}

# Resource Manager supplies credentials itself. From the CLI, the provider reads ~/.oci/config
# (profile DEFAULT unless config_file_profile is set).
provider "oci" {
  region              = var.region
  config_file_profile = var.config_file_profile
}

# IAM-style objects (security attribute namespaces, ZPR policies) live in the home region.
provider "oci" {
  alias               = "home"
  region              = var.home_region
  config_file_profile = var.config_file_profile
}
