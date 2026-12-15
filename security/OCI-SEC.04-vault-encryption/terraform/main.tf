variable "parent_compartment_ocid" {
  type    = string
  default = null
}

# Fixed (review S11): DEFAULT (shared HSM partition) is the portfolio choice. VIRTUAL_PRIVATE
# gives a dedicated partition but is billed per vault-hour until deletion completes, and deletion
# waits 7-30 days. Check https://www.oracle.com/security/cloud-security/pricing/ first.
variable "vault_type" {
  type    = string
  default = "DEFAULT"
  validation {
    condition     = contains(["DEFAULT", "VIRTUAL_PRIVATE"], var.vault_type)
    error_message = "DEFAULT or VIRTUAL_PRIVATE."
  }
}

variable "enable_shred_demo" {
  type        = bool
  default     = true
  description = "A second key + bucket used only to show crypto-shredding (scripts/crypto-shred.sh)."
}

locals {
  parent = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  tags   = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.04" }
  c      = { for x in data.oci_identity_compartments.sec.compartments : trimprefix(x.name, "oci-sec-") => x.id }
  ns     = data.oci_objectstorage_namespace.this.namespace
}

data "oci_identity_compartments" "sec" {
  compartment_id = local.parent
  filter {
    name   = "name"
    values = ["oci-sec-security", "oci-sec-workloads"]
  }
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

# ======================= 4.1 Vault and keys =======================
resource "oci_kms_vault" "this" {
  compartment_id = local.c.security
  display_name   = "oci-sec-vault"
  vault_type     = var.vault_type
  freeform_tags  = local.tags
}

resource "oci_kms_key" "master" {
  compartment_id      = local.c.security
  display_name        = "oci-sec-master-key"
  management_endpoint = oci_kms_vault.this.management_endpoint
  protection_mode     = "HSM"
  key_shape {
    algorithm = "AES"
    length    = 32 # bytes = AES-256
  }
  freeform_tags = local.tags
}

resource "oci_kms_key" "shred" {
  count               = var.enable_shred_demo ? 1 : 0
  compartment_id      = local.c.security
  display_name        = "oci-sec-shred-demo-key"
  management_endpoint = oci_kms_vault.this.management_endpoint
  protection_mode     = "HSM"
  key_shape {
    algorithm = "AES"
    length    = 32
  }
  freeform_tags = local.tags
}

# Fixed (review S12): services need permission to use the key before a bucket or volume can be
# encrypted with it.
resource "oci_identity_policy" "key_services" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-key-service-policy"
  description    = "Lets Object Storage and Block Volume use keys in oci-sec-security"
  statements = [
    "Allow service objectstorage-${var.region} to use keys in compartment id ${local.c.security}",
    "Allow service blockstorage to use keys in compartment id ${local.c.security}",
  ]
  freeform_tags = local.tags
}

# ======================= 4.2 Crypto-shredding demo =======================
resource "oci_objectstorage_bucket" "shred" {
  count          = var.enable_shred_demo ? 1 : 0
  compartment_id = local.c.workloads
  namespace      = local.ns
  name           = "oci-sec-crypto-shred-demo"
  access_type    = "NoPublicAccess"
  kms_key_id     = oci_kms_key.shred[0].id
  freeform_tags  = local.tags
  depends_on     = [oci_identity_policy.key_services]
}

# ======================= 4.3 Secret =======================
# Fixed (review S13): the vault generates the password, so it never sits in tfvars or the state.
resource "oci_vault_secret" "db" {
  compartment_id         = local.c.security
  vault_id               = oci_kms_vault.this.id
  key_id                 = oci_kms_key.master.id
  secret_name            = "app-db-password"
  description            = "Database password for the app tier (vault-generated)"
  enable_auto_generation = true
  secret_generation_context {
    generation_type     = "PASSPHRASE"
    generation_template = "DBPASSWORD"
    passphrase_length   = 24
  }
  secret_rules {
    rule_type                                     = "SECRET_EXPIRY_RULE"
    secret_version_expiry_interval                = "P90D"
    is_secret_content_retrieval_blocked_on_expiry = false
  }
  secret_rules {
    rule_type                              = "SECRET_REUSE_RULE"
    is_enforced_on_deleted_secret_versions = true
  }
  freeform_tags = local.tags
}

output "master_key_id" {
  description = "Set OCI-SEC.01 audit_bucket_kms_key_id to this and re-apply it."
  value       = oci_kms_key.master.id
}

output "vault_id" {
  value = oci_kms_vault.this.id
}

output "secret_id" {
  value = oci_vault_secret.db.id
}

output "shred_demo" {
  value = var.enable_shred_demo ? "Upload a file to oci-sec-crypto-shred-demo, then run scripts/crypto-shred.sh. Download fails once the key is disabled." : "disabled"
}

output "destroy_note" {
  value = "terraform destroy SCHEDULES key and vault deletion (7-30 days). They show 'Pending Deletion' until then; a DEFAULT vault costs nothing while it waits."
}
