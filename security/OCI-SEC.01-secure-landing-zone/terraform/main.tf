variable "parent_compartment_ocid" {
  type        = string
  default     = null
  description = "Where the four compartments go. Default (null) = the tenancy root."
}

variable "audit_bucket_kms_key_id" {
  type        = string
  default     = null
  description = "OCI-SEC.04 sets this: the vault key that encrypts the audit bucket. Null = Oracle-managed key."
}

variable "audit_retention_days" {
  type        = number
  default     = 0
  description = "OCI-SEC.09 sets this (e.g. 365): a retention rule makes audit objects undeletable for that long. 0 = no rule."
}

variable "audit_retention_lock_time" {
  type        = string
  default     = null
  description = "⚠️ IRREVERSIBLE. RFC 3339 time (at least 14 days ahead) when the retention rule locks for good. Null = never locks."
}

locals {
  parent = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  tags   = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.01" }

  # Fixed (review S1): siblings, not a nested chain, so a grant on one never inherits into another.
  compartments = {
    security  = { desc = "Vault, keys, Cloud Guard, audit export", delete = true }
    network   = { desc = "VCNs, DRG, gateways, load balancers, DNS", delete = true }
    workloads = { desc = "Production compute, databases, application services", delete = true }
    sandbox   = { desc = "Development and test. No production data.", delete = true }
  }
  c = { for k, v in oci_identity_compartment.this : k => v.id }
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

# ======================= 1.1 Compartments =======================
resource "oci_identity_compartment" "this" {
  provider       = oci.home
  for_each       = local.compartments
  compartment_id = local.parent
  name           = "oci-sec-${each.key}"
  description    = each.value.desc
  enable_delete  = each.value.delete # lab: lets terraform destroy remove them (deletion takes a while)
  freeform_tags  = local.tags
}

# ======================= 1.2 Groups (zero members) =======================
locals {
  groups = {
    security-admins = "Vault, Cloud Guard, Security Zones, audit configuration"
    network-admins  = "VCNs, DRG, gateways, load balancers, DNS"
    workload-admins = "Compute, block storage, object storage in workloads"
    auditors        = "Read-only across the tenancy"
    break-glass     = "Emergency admin. ZERO standing members."
  }
}

# These land in the Default identity domain, which is the one policies name without a prefix.
resource "oci_identity_group" "this" {
  provider       = oci.home
  for_each       = local.groups
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-${each.key}"
  description    = each.value
  freeform_tags  = local.tags
}

# ======================= 1.3 Policies (root, scoped by compartment OCID) =======================
# Compartment OCIDs instead of names, so the statements stay right if the parent isn't the root.
locals {
  policies = {
    security-admins = [
      "Allow group oci-sec-security-admins to manage vaults in compartment id ${local.c.security}",
      "Allow group oci-sec-security-admins to manage keys in compartment id ${local.c.security}",
      "Allow group oci-sec-security-admins to manage secret-family in compartment id ${local.c.security}",
      "Allow group oci-sec-security-admins to manage cloud-guard-family in tenancy", # includes security-zone and security-recipe
      "Allow group oci-sec-security-admins to manage vss-family in tenancy",
      "Allow group oci-sec-security-admins to manage logging-family in compartment id ${local.c.security}",
      "Allow group oci-sec-security-admins to manage serviceconnectors in compartment id ${local.c.security}",
      "Allow group oci-sec-security-admins to read audit-events in tenancy", # Fixed: "manage audit-events" grants nothing beyond read
      "Allow group oci-sec-security-admins to read all-resources in tenancy",
    ]
    network-admins = [
      "Allow group oci-sec-network-admins to manage virtual-network-family in compartment id ${local.c.network}",
      "Allow group oci-sec-network-admins to manage load-balancers in compartment id ${local.c.network}",
      "Allow group oci-sec-network-admins to manage network-load-balancers in compartment id ${local.c.network}",
      "Allow group oci-sec-network-admins to manage dns in compartment id ${local.c.network}",
      "Allow group oci-sec-network-admins to manage waas-family in compartment id ${local.c.network}",
      "Allow group oci-sec-network-admins to use keys in compartment id ${local.c.security}",
      "Allow group oci-sec-network-admins to read virtual-network-family in tenancy",
    ]
    workload-admins = [
      "Allow group oci-sec-workload-admins to manage instance-family in compartment id ${local.c.workloads}",
      "Allow group oci-sec-workload-admins to manage volume-family in compartment id ${local.c.workloads}",
      "Allow group oci-sec-workload-admins to manage object-family in compartment id ${local.c.workloads}",
      "Allow group oci-sec-workload-admins to manage autonomous-database-family in compartment id ${local.c.workloads}",
      "Allow group oci-sec-workload-admins to use virtual-network-family in compartment id ${local.c.network}",
      "Allow group oci-sec-workload-admins to use keys in compartment id ${local.c.security}",
      "Allow group oci-sec-workload-admins to read secret-bundles in compartment id ${local.c.security}",
    ]
    auditors = [
      "Allow group oci-sec-auditors to inspect all-resources in tenancy",
      "Allow group oci-sec-auditors to read audit-events in tenancy",
      "Allow group oci-sec-auditors to read buckets in tenancy",
      "Allow group oci-sec-auditors to read objectstorage-namespaces in tenancy",
      "Allow group oci-sec-auditors to read cloud-guard-family in tenancy",
    ]
    break-glass = [
      "Allow group oci-sec-break-glass to manage all-resources in tenancy",
    ]
  }
}

resource "oci_identity_policy" "groups" {
  provider       = oci.home
  for_each       = local.policies
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-${each.key}-policy"
  description    = "OCI-SEC.01 least-privilege policy for oci-sec-${each.key}"
  statements     = each.value
  freeform_tags  = local.tags
  depends_on     = [oci_identity_group.this]
}

# ======================= 1.4 Tags =======================
resource "oci_identity_tag_namespace" "sec" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-tags"
  description    = "Cost attribution and access control tags"
  freeform_tags  = local.tags
}

resource "oci_identity_tag" "environment" {
  provider         = oci.home
  tag_namespace_id = oci_identity_tag_namespace.sec.id
  name             = "Environment"
  description      = "prod, nonprod or sandbox"
  is_cost_tracking = true
  validator {
    validator_type = "ENUM"
    values         = ["prod", "nonprod", "sandbox"]
  }
}

resource "oci_identity_tag" "owner" {
  provider         = oci.home
  tag_namespace_id = oci_identity_tag_namespace.sec.id
  name             = "Owner"
  description      = "Team or person accountable for the resource"
}

resource "oci_identity_tag" "managed_by" {
  provider         = oci.home
  tag_namespace_id = oci_identity_tag_namespace.sec.id
  name             = "ManagedBy"
  description      = "How the resource is managed"
  validator {
    validator_type = "ENUM"
    values         = ["terraform", "resource-manager", "console"]
  }
}

# ======================= 1.5 Audit export =======================
# Fixed (review S2, S3): one visibility setting (NoPublicAccess), and versioning OFF, because a
# retention rule (OCI-SEC.09) can't be added to a versioned bucket.
resource "oci_objectstorage_bucket" "audit" {
  compartment_id        = local.c.security
  namespace             = data.oci_objectstorage_namespace.this.namespace
  name                  = "oci-sec-audit-logs"
  access_type           = "NoPublicAccess"
  versioning            = "Disabled"
  storage_tier          = "Standard"
  object_events_enabled = true
  kms_key_id            = var.audit_bucket_kms_key_id
  dynamic "retention_rules" {
    for_each = var.audit_retention_days > 0 ? [1] : []
    content {
      display_name = "oci-sec-audit-retention"
      duration {
        time_amount = var.audit_retention_days
        time_unit   = "DAYS"
      }
      time_rule_locked = var.audit_retention_lock_time
    }
  }
  freeform_tags = local.tags
}

# Fixed (review S4): lifecycle rules only run if Object Storage may manage the objects.
resource "oci_identity_policy" "objectstorage_service" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-objectstorage-service-policy"
  description    = "Lets Object Storage run lifecycle rules in oci-sec-security"
  statements = [
    "Allow service objectstorage-${var.region} to manage object-family in compartment id ${local.c.security}",
  ]
  freeform_tags = local.tags
}

resource "oci_objectstorage_object_lifecycle_policy" "audit" {
  namespace = data.oci_objectstorage_namespace.this.namespace
  bucket    = oci_objectstorage_bucket.audit.name
  rules {
    name        = "archive-after-90-days"
    action      = "ARCHIVE"
    is_enabled  = true
    time_amount = 90
    time_unit   = "DAYS"
    target      = "objects"
    object_name_filter {
      inclusion_prefixes = ["audit/"]
    }
  }
  rules {
    name        = "delete-after-365-days"
    action      = "DELETE"
    is_enabled  = true
    time_amount = 365
    time_unit   = "DAYS"
    target      = "objects"
    object_name_filter {
      inclusion_prefixes = ["audit/"]
    }
  }
  depends_on = [oci_identity_policy.objectstorage_service]
}

# Fixed (review S5): the tenancy-wide audit source is _Audit_Include_Subcompartment in the root.
resource "oci_identity_policy" "sch_audit" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-sch-audit-to-bucket"
  description    = "Lets the audit connector write to oci-sec-audit-logs"
  statements = [
    "Allow any-user to manage objects in compartment id ${local.c.security} where all {request.principal.type='serviceconnector', target.bucket.name='oci-sec-audit-logs', request.principal.compartment.id='${local.c.security}'}",
  ]
  freeform_tags = local.tags
}

resource "oci_sch_service_connector" "audit" {
  compartment_id = local.c.security
  display_name   = "oci-sec-audit-connector"
  description    = "Every audit event in the tenancy to Object Storage"
  source {
    kind = "logging"
    log_sources {
      compartment_id = var.tenancy_ocid
      log_group_id   = "_Audit_Include_Subcompartment"
    }
  }
  target {
    kind                       = "objectStorage"
    namespace                  = data.oci_objectstorage_namespace.this.namespace
    bucket                     = oci_objectstorage_bucket.audit.name
    object_name_prefix         = "audit/"
    batch_rollover_size_in_mbs = 100
    batch_rollover_time_in_ms  = 60000
  }
  freeform_tags = local.tags
  depends_on    = [oci_identity_policy.sch_audit]
}

output "compartments" {
  value = local.c
}

output "groups" {
  value = { for k, g in oci_identity_group.this : k => g.id }
}

output "audit_bucket" {
  value = oci_objectstorage_bucket.audit.name
}

output "checks" {
  value = [
    "Every group shows 0 members: Identity > Domains > Default > Groups.",
    "After ~5 minutes: Object Storage > oci-sec-audit-logs > audit/ holds objects.",
    "oci-sec-workloads users can't read keys: try 'oci kms management key list' as a workload admin.",
  ]
}
