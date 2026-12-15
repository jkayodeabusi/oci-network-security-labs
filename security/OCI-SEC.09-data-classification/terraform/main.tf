variable "parent_compartment_ocid" {
  type    = string
  default = null
}

# Fixed (review S15, S21): the doc put a public Always Free ADB with a customer-managed key into
# the Maximum Security zone. Always Free can't use a CMK or a private endpoint, and the zone
# blocks public databases. Pick one of two modes that actually deploy:
#   always_free  - Always Free ADB in oci-sec-sandbox (outside the zone), public endpoint
#                  limited to client_cidrs, Oracle-managed key. $0.
#   paid_private - paid ADB in oci-sec-workloads: private endpoint in the spoke DB subnet,
#                  OCI-SEC.04 master key. ⚠️ 2 ECPU minimum, billed per ECPU-hour + storage.
variable "adb_mode" {
  type    = string
  default = "always_free"
  validation {
    condition     = contains(["always_free", "paid_private"], var.adb_mode)
    error_message = "always_free or paid_private."
  }
}

variable "client_cidrs" {
  type        = list(string)
  default     = []
  description = "always_free mode: public IPs allowed to connect (your IP /32). Empty = nobody."
}

variable "enable_data_safe" {
  type    = bool
  default = true
}

variable "enable_discovery" {
  type        = bool
  default     = false
  description = "Create the sensitive data model + masking policy. Set true AFTER running sql/01-seed.sql, or discovery finds nothing."
}

variable "discovery_schemas" {
  type    = list(string)
  default = ["AGBABULLC_HR"]
}

locals {
  parent    = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  tags      = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.09" }
  c         = { for x in data.oci_identity_compartments.sec.compartments : trimprefix(x.name, "oci-sec-") => x.id }
  free      = var.adb_mode == "always_free"
  adb_comp  = local.free ? local.c.sandbox : local.c.workloads
  spoke_id  = one(data.oci_core_vcns.spoke.virtual_networks[*].id)
  db_subnet = one([for s in data.oci_core_subnets.spoke.subnets : s.id if s.display_name == "oci-sec-spoke-db"])
  db_nsg    = one(data.oci_core_network_security_groups.db.network_security_groups[*].id)
  vault_id  = local.free ? null : one([for v in data.oci_kms_vaults.sec[0].vaults : v.id if v.display_name == "oci-sec-vault" && v.state == "ACTIVE"])
  vault_ep  = local.free ? null : one([for v in data.oci_kms_vaults.sec[0].vaults : v.management_endpoint if v.display_name == "oci-sec-vault" && v.state == "ACTIVE"])
  key_id    = local.free ? null : one([for k in data.oci_kms_keys.sec[0].keys : k.id if k.display_name == "oci-sec-master-key" && k.state == "ENABLED"])
}

data "oci_identity_compartments" "sec" {
  compartment_id = local.parent
  filter {
    name   = "name"
    values = ["oci-sec-security", "oci-sec-network", "oci-sec-workloads", "oci-sec-sandbox"]
  }
}

data "oci_core_vcns" "spoke" {
  compartment_id = local.c.network
  display_name   = "oci-sec-spoke-vcn"
}

data "oci_core_subnets" "spoke" {
  compartment_id = local.c.network
  vcn_id         = local.spoke_id
}

data "oci_core_network_security_groups" "db" {
  compartment_id = local.c.network
  vcn_id         = local.spoke_id
  display_name   = "oci-sec-nsg-db"
}

data "oci_kms_vaults" "sec" {
  count          = local.free ? 0 : 1
  compartment_id = local.c.security
}

data "oci_kms_keys" "sec" {
  count               = local.free ? 0 : 1
  compartment_id      = local.c.security
  management_endpoint = local.vault_ep
}

# ======================= 9.1 Autonomous Database =======================
# CMK on ADB needs the database itself to be allowed to use the key.
resource "oci_identity_dynamic_group" "adb" {
  provider       = oci.home
  count          = local.free ? 0 : 1
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-adb"
  description    = "Autonomous Databases in oci-sec-workloads (for CMK)"
  matching_rule  = "ALL {resource.type = 'autonomousdatabase', resource.compartment.id = '${local.c.workloads}'}"
  freeform_tags  = local.tags
}

resource "oci_identity_policy" "adb_key" {
  provider       = oci.home
  count          = local.free ? 0 : 1
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-adb-key-policy"
  description    = "Lets workload ADBs use the OCI-SEC.04 key"
  statements = [
    "Allow dynamic-group oci-sec-adb to use keys in compartment id ${local.c.security}",
    "Allow dynamic-group oci-sec-adb to use vaults in compartment id ${local.c.security}",
  ]
  freeform_tags = local.tags
  depends_on    = [oci_identity_dynamic_group.adb]
}

resource "random_password" "admin" {
  length           = 20
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 1
  override_special = "#_"
}

resource "oci_database_autonomous_database" "this" {
  compartment_id          = local.adb_comp
  display_name            = "oci-sec-adb"
  db_name                 = "ocisecadb"
  db_workload             = "OLTP"
  is_free_tier            = local.free
  compute_model           = "ECPU"
  compute_count           = local.free ? null : 2 # Always Free size is fixed
  data_storage_size_in_gb = local.free ? null : 20
  license_model           = local.free ? null : "LICENSE_INCLUDED"
  # The admin password is in the Terraform state. Rotate it after the lab (sql/03-rotate-admin.sql)
  # or point secret_id at a Vault secret in your own build.
  admin_password = random_password.admin.result

  # always_free: public endpoint, but only from your IP, with mTLS wallets.
  whitelisted_ips             = local.free ? var.client_cidrs : null
  is_mtls_connection_required = local.free ? true : false

  # paid_private: private endpoint in the spoke DB subnet behind the DB NSG, CMK from OCI-SEC.04.
  subnet_id              = local.free ? null : local.db_subnet
  nsg_ids                = local.free ? null : [local.db_nsg]
  private_endpoint_label = local.free ? null : "ocisecadb"
  kms_key_id             = local.key_id
  vault_id               = local.vault_id

  freeform_tags = local.tags
  depends_on    = [oci_identity_policy.adb_key]
}

# ======================= 9.2 Data Safe =======================
resource "oci_data_safe_data_safe_configuration" "this" {
  count          = var.enable_data_safe ? 1 : 0
  compartment_id = var.tenancy_ocid
  is_enabled     = true
}

resource "oci_data_safe_data_safe_private_endpoint" "this" {
  count          = var.enable_data_safe && !local.free ? 1 : 0
  compartment_id = local.c.workloads
  display_name   = "oci-sec-datasafe-pe"
  vcn_id         = local.spoke_id
  subnet_id      = local.db_subnet
  nsg_ids        = [local.db_nsg]
  freeform_tags  = local.tags
}

resource "oci_data_safe_target_database" "adb" {
  count          = var.enable_data_safe ? 1 : 0
  compartment_id = local.adb_comp
  display_name   = "oci-sec-adb-target"
  database_details {
    database_type          = "AUTONOMOUS_DATABASE"
    infrastructure_type    = "ORACLE_CLOUD"
    autonomous_database_id = oci_database_autonomous_database.this.id
  }
  dynamic "connection_option" {
    for_each = local.free ? [] : [1]
    content {
      connection_type              = "PRIVATE_ENDPOINT"
      datasafe_private_endpoint_id = oci_data_safe_data_safe_private_endpoint.this[0].id
    }
  }
  freeform_tags = local.tags
  depends_on    = [oci_data_safe_data_safe_configuration.this]
}

resource "oci_data_safe_security_assessment" "adb" {
  count                   = var.enable_data_safe ? 1 : 0
  compartment_id          = local.adb_comp
  target_id               = oci_data_safe_target_database.adb[0].id
  display_name            = "oci-sec-adb-assessment"
  description             = "Baseline: users, privileges, encryption, auditing, configuration"
  is_assessment_scheduled = true
  schedule                = "v1;FREQ=WEEKLY;BYDAY=SU;BYHOUR=2"
  freeform_tags           = local.tags
}

# ======================= 9.3 Discovery and masking =======================
resource "oci_data_safe_sensitive_data_model" "hr" {
  count                             = var.enable_data_safe && var.enable_discovery ? 1 : 0
  compartment_id                    = local.adb_comp
  target_id                         = oci_data_safe_target_database.adb[0].id
  display_name                      = "oci-sec-hr-sdm"
  description                       = "PII and financial columns in the seeded HR schema"
  schemas_for_discovery             = var.discovery_schemas
  is_include_all_sensitive_types    = true
  is_sample_data_collection_enabled = false # don't copy real values into Data Safe
  freeform_tags                     = local.tags
}

# Fixed (review S23): the doc promised masking but gave no steps.
resource "oci_data_safe_masking_policy" "hr" {
  count                                = var.enable_data_safe && var.enable_discovery ? 1 : 0
  compartment_id                       = local.adb_comp
  display_name                         = "oci-sec-hr-masking"
  description                          = "Masks every column the SDM found, for copies to test"
  add_masking_columns_from_sdm_trigger = 1
  column_source {
    column_source           = "SENSITIVE_DATA_MODEL"
    sensitive_data_model_id = oci_data_safe_sensitive_data_model.hr[0].id
  }
  freeform_tags = local.tags
}

output "adb_mode" {
  value = var.adb_mode
}

output "adb_connect" {
  value = local.free ? "Database Actions (SQL) from the console, or download the wallet: Autonomous Database > oci-sec-adb > Database connection." : "Private endpoint ${oci_database_autonomous_database.this.private_endpoint_ip}: connect from the app endpoint (10.1.0.10) through a Bastion session."
}

output "admin_password" {
  value     = random_password.admin.result
  sensitive = true
}

output "next_steps" {
  value = [
    "1. Run sql/01-seed.sql as ADMIN (Database Actions > SQL).",
    "2. Re-apply with enable_discovery = true; review the SDM in Data Safe > Data Discovery.",
    "3. Optional: sql/02-database-vault.sql (paid_private only: Database Vault isn't on Always Free).",
    "4. Retention on the audit bucket: OCI-SEC.01 audit_retention_days = 365 (lock stays off unless you set audit_retention_lock_time).",
  ]
}
