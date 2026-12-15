variable "parent_compartment_ocid" {
  type    = string
  default = null
}

variable "corp_public_cidrs" {
  type        = list(string)
  default     = ["198.51.100.0/24"] # TEST-NET-2 placeholder: put your office or VPN egress range here
  description = "Public ranges your API calls come from."
}

locals {
  parent = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  tags   = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.03" }
  c      = { for x in data.oci_identity_compartments.sec.compartments : trimprefix(x.name, "oci-sec-") => x.id }
}

data "oci_identity_compartments" "sec" {
  compartment_id = local.parent
  filter {
    name   = "name"
    values = ["oci-sec-security", "oci-sec-network", "oci-sec-workloads", "oci-sec-sandbox"]
  }
}

data "oci_core_vcns" "hub" {
  compartment_id = local.c.network
  display_name   = "oci-sec-hub-vcn"
}

# ======================= 3.2 Dynamic groups =======================
# Instances and functions get identities of their own, so no API keys live on servers.
resource "oci_identity_dynamic_group" "instances" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-workload-instances"
  description    = "Every compute instance in oci-sec-workloads"
  matching_rule  = "ALL {instance.compartment.id = '${local.c.workloads}'}"
  freeform_tags  = local.tags
}

resource "oci_identity_dynamic_group" "functions" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-ir-functions"
  description    = "Incident-response functions in oci-sec-security (OCI-SEC.10)"
  matching_rule  = "ALL {resource.type = 'fnfunc', resource.compartment.id = '${local.c.security}'}"
  freeform_tags  = local.tags
}

resource "oci_identity_policy" "dynamic_groups" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-dynamic-group-policy"
  description    = "What instance and function identities may do"
  statements = [
    # Instances read only secrets whose name starts with app- (OCI-SEC.04 creates app-db-password).
    "Allow dynamic-group oci-sec-workload-instances to read secret-bundles in compartment id ${local.c.security} where target.secret.name = /app-*/",
    "Allow dynamic-group oci-sec-workload-instances to use keys in compartment id ${local.c.security}",
    "Allow dynamic-group oci-sec-workload-instances to read objects in compartment id ${local.c.workloads}",
    # IR functions may quarantine (move/stop) instances, nothing else.
    "Allow dynamic-group oci-sec-ir-functions to use instances in compartment id ${local.c.workloads}",
    "Allow dynamic-group oci-sec-ir-functions to manage network-security-groups in compartment id ${local.c.network}",
  ]
  freeform_tags = local.tags
  depends_on    = [oci_identity_dynamic_group.instances, oci_identity_dynamic_group.functions]
}

# ======================= 3.3 Network source =======================
resource "oci_identity_network_source" "corp" {
  provider           = oci.home
  compartment_id     = var.tenancy_ocid
  name               = "oci-sec-corp-network"
  description        = "Corporate egress ranges plus the hub VCN"
  public_source_list = var.corp_public_cidrs
  virtual_source_list {
    vcn_id    = one(data.oci_core_vcns.hub.virtual_networks[*].id)
    ip_ranges = ["10.0.0.0/16"]
  }
  freeform_tags = local.tags
}

# Fixed (review S10): a network source only RESTRICTS where a call may come from. It doesn't
# trigger MFA. This group's rights only work from the listed ranges.
resource "oci_identity_group" "api_operators" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-api-operators"
  description    = "Automation operators: rights apply only from oci-sec-corp-network"
  freeform_tags  = local.tags
}

resource "oci_identity_policy" "network_source" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-api-operators-policy"
  description    = "Rights conditioned on the corporate network source"
  statements = [
    "Allow group oci-sec-api-operators to manage instance-family in compartment id ${local.c.workloads} where request.networkSource.name = 'oci-sec-corp-network'",
    "Allow group oci-sec-api-operators to read all-resources in compartment id ${local.c.workloads} where request.networkSource.name = 'oci-sec-corp-network'",
  ]
  freeform_tags = local.tags
  depends_on    = [oci_identity_group.api_operators, oci_identity_network_source.corp]
}

output "dynamic_groups" {
  value = [oci_identity_dynamic_group.instances.name, oci_identity_dynamic_group.functions.name]
}

output "federation_next_step" {
  value = "Keycloak SAML federation is done in the console (console-guide.md, section 3.1): it needs the Keycloak metadata XML and a test login."
}
