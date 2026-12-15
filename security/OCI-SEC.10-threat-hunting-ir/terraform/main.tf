variable "parent_compartment_ocid" {
  type    = string
  default = null
}

variable "incident_id" {
  type        = string
  default     = "lab-0001"
  description = "Short incident reference used in the evidence bucket name (lowercase letters, digits, -)."
  validation {
    condition     = can(regex("^[a-z0-9-]{3,30}$", var.incident_id))
    error_message = "3-30 lowercase letters, digits or hyphens."
  }
}

variable "evidence_retention_days" {
  type        = number
  default     = 2555 # ~7 years
  description = "Objects can't be changed or deleted for this long while the rule exists. The rule itself can be removed unless locked."
}

variable "evidence_lock_time" {
  type        = string
  default     = null
  description = "⚠️ IRREVERSIBLE. RFC 3339 time (14+ days ahead) when the evidence rule locks for good. Leave null in a lab."
}

variable "webhook_url" {
  type        = string
  default     = ""
  description = "HTTPS endpoint (chat or ticketing webhook) subscribed to the OCI-SEC.06 alert topic. OCI sends a confirmation request first."
}

locals {
  parent = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  tags   = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.10" }
  c      = { for x in data.oci_identity_compartments.sec.compartments : trimprefix(x.name, "oci-sec-") => x.id }
  ns     = data.oci_objectstorage_namespace.this.namespace
}

data "oci_identity_compartments" "sec" {
  compartment_id = local.parent
  filter {
    name   = "name"
    values = ["oci-sec-security"]
  }
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

data "oci_ons_notification_topics" "alerts" {
  provider       = oci.home
  compartment_id = local.c.security
  name           = "oci-sec-security-alerts"
}

# ======================= 10.1 Alert routing to the responders' tool =======================
resource "oci_ons_subscription" "webhook" {
  provider       = oci.home
  count          = var.webhook_url != "" ? 1 : 0
  compartment_id = local.c.security
  topic_id       = one(data.oci_ons_notification_topics.alerts.notification_topics[*].topic_id)
  protocol       = "HTTPS"
  endpoint       = var.webhook_url
}

# ======================= 10.2 Evidence bucket =======================
# Fixed (review S22): retention without a lock by default. A locked rule can never be removed and
# blocks deleting the bucket until the last object ages out.
resource "oci_objectstorage_bucket" "evidence" {
  compartment_id        = local.c.security
  namespace             = local.ns
  name                  = "oci-sec-incident-${var.incident_id}"
  access_type           = "NoPublicAccess"
  versioning            = "Disabled" # retention rules need versioning off
  object_events_enabled = true
  retention_rules {
    display_name = "evidence-hold"
    duration {
      time_amount = var.evidence_retention_days
      time_unit   = "DAYS"
    }
    time_rule_locked = var.evidence_lock_time
  }
  freeform_tags = merge(local.tags, { Incident = var.incident_id })
}

output "evidence_bucket" {
  value = oci_objectstorage_bucket.evidence.name
}

output "playbook" {
  value = [
    "DETECT      queries/ in Logging Analytics, or scripts/collect-evidence.sh without Logging Analytics",
    "CONTAIN     scripts/contain-user.sh <domain_url> <user_name>  (dry run first; --apply to act)",
    "INVESTIGATE scripts/collect-evidence.sh <compartment_ocid> <principal> <start> <end>",
    "PRESERVE    upload the evidence files to ${oci_objectstorage_bucket.evidence.name}",
    "RECOVER     console-guide.md step 10.5",
  ]
}

output "cleanup_note" {
  value = "terraform destroy fails while objects are under retention. Delete the retention rule in the console (possible while unlocked), empty the bucket, then destroy."
}
