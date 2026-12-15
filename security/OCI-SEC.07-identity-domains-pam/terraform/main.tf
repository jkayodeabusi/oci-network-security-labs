# OCI-SEC.07 is a console project on purpose. MFA, session settings and sign-on policies decide
# whether anyone (you included) can sign in. A bad apply can lock the tenancy out, so those
# changes are made by hand with a second browser session open (console-guide.md).
# This Terraform only READS: it finds the Default domain and lists the privileged groups'
# members, so the access review in step 7.5 starts from data, not memory.

variable "privileged_groups" {
  type    = list(string)
  default = ["Administrators", "oci-sec-security-admins", "oci-sec-network-admins", "oci-sec-workload-admins", "oci-sec-break-glass"]
}

data "oci_identity_domains" "default" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  display_name   = "Default"
}

locals {
  domain_url = one(data.oci_identity_domains.default.domains[*].url)
}

data "oci_identity_domains_groups" "privileged" {
  provider      = oci.home
  for_each      = toset(var.privileged_groups)
  idcs_endpoint = local.domain_url
  group_filter  = "displayName eq \"${each.key}\""
  attributes    = "displayName,members"
}

output "default_domain_url" {
  description = "Pass this to the scripts in ../scripts as the --endpoint."
  value       = local.domain_url
}

output "privileged_members" {
  description = "Everyone with standing access. oci-sec-break-glass must be empty."
  value = {
    for g, d in data.oci_identity_domains_groups.privileged :
    g => flatten([for grp in d.groups : [for m in grp.members : m.name]])
  }
}
