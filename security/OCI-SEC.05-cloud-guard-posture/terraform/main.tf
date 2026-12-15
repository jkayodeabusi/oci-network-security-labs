variable "parent_compartment_ocid" {
  type    = string
  default = null
}

variable "manage_cloud_guard_enablement" {
  type        = bool
  default     = true
  description = "Turn Cloud Guard on from here. Set false if it is already on and someone else owns that setting; destroying this resource turns Cloud Guard OFF."
}

variable "cloud_guard_target_compartment" {
  type        = string
  default     = "sandbox"
  description = "Where the custom detector + auto-remediation target goes. sandbox by default: the break-it test makes a public bucket there."
}

variable "enable_security_zone" {
  type    = bool
  default = true
}

variable "enable_vss" {
  type    = bool
  default = true
}

locals {
  parent = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  tags   = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.05" }
  c      = { for x in data.oci_identity_compartments.sec.compartments : trimprefix(x.name, "oci-sec-") => x.id }

  oracle_detector  = { for r in data.oci_cloud_guard_detector_recipes.oracle.detector_recipe_collection[0].items : r.display_name => r.id... if r.owner == "ORACLE" }
  oracle_responder = try(([for r in data.oci_cloud_guard_responder_recipes.oracle.responder_recipe_collection[0].items : r.id if r.owner == "ORACLE"])[0], null)
  max_recipe       = try(([for r in data.oci_cloud_guard_security_recipes.all.security_recipe_collection[0].items : r.id if r.owner == "ORACLE" && can(regex("(?i)maximum security", r.display_name))])[0], null)
}

data "oci_identity_compartments" "sec" {
  compartment_id = local.parent
  filter {
    name   = "name"
    values = ["oci-sec-security", "oci-sec-workloads", "oci-sec-sandbox"]
  }
}

# ======================= 5.1 Cloud Guard =======================
# Fixed (review S16): Cloud Guard does nothing useful until it can read the tenancy.
# Statements copied from Oracle's "Getting Started with Cloud Guard" page.
resource "oci_identity_policy" "cloud_guard" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-cloudguard-service-policy"
  description    = "Cloud Guard service read access (Oracle's required list)"
  statements = [
    "allow service cloudguard to manage cloudevents-rules in tenancy where target.rule.type='managed'",
    "allow service cloudguard to read audit-events in tenancy",
    "allow service cloudguard to read authentication-policies in tenancy",
    "allow service cloudguard to read autonomous-database-family in tenancy",
    "allow service cloudguard to read compartments in tenancy",
    "allow service cloudguard to read compute-management-family in tenancy",
    "allow service cloudguard to read database-family in tenancy",
    "allow service cloudguard to read data-safe-family in tenancy",
    "allow service cloudguard to read dynamic-groups in tenancy",
    "allow service cloudguard to read groups in tenancy",
    "allow service cloudguard to read instance-family in tenancy",
    "allow service cloudguard to read keys in tenancy",
    "allow service cloudguard to read load-balancers in tenancy",
    "allow service cloudguard to read log-groups in tenancy",
    "allow service cloudguard to read object-family in tenancy",
    "allow service cloudguard to read policies in tenancy",
    "allow service cloudguard to read tenancies in tenancy",
    "allow service cloudguard to read users in tenancy",
    "allow service cloudguard to read vaults in tenancy",
    "allow service cloudguard to read virtual-network-family in tenancy",
    "allow service cloudguard to read volume-family in tenancy",
    "allow service cloudguard to use network-security-groups in tenancy",
  ]
  freeform_tags = local.tags
}

resource "oci_cloud_guard_cloud_guard_configuration" "this" {
  provider              = oci.home
  count                 = var.manage_cloud_guard_enablement ? 1 : 0
  compartment_id        = var.tenancy_ocid
  reporting_region      = var.home_region
  status                = "ENABLED"
  self_manage_resources = false
  depends_on            = [oci_identity_policy.cloud_guard]
}

data "oci_cloud_guard_detector_recipes" "oracle" {
  compartment_id = var.tenancy_ocid
  depends_on     = [oci_cloud_guard_cloud_guard_configuration.this]
}

data "oci_cloud_guard_responder_recipes" "oracle" {
  compartment_id = var.tenancy_ocid
  depends_on     = [oci_cloud_guard_cloud_guard_configuration.this]
}

# Clone the Oracle configuration recipe so its rules can be changed (Oracle's own can't be).
resource "oci_cloud_guard_detector_recipe" "config" {
  compartment_id            = local.c.security
  display_name              = "oci-sec-config-detector"
  description               = "Clone of OCI Configuration Detector Recipe: public buckets are CRITICAL"
  source_detector_recipe_id = local.oracle_detector["OCI Configuration Detector Recipe"][0]
  detector_rules {
    detector_rule_id = "BUCKET_IS_PUBLIC"
    details {
      is_enabled = true
      risk_level = "CRITICAL"
    }
  }
  freeform_tags = local.tags
}

resource "oci_cloud_guard_responder_recipe" "this" {
  compartment_id             = local.c.security
  display_name               = "oci-sec-responder"
  description                = "Clone of OCI Responder Recipe with MAKE_BUCKET_PRIVATE on"
  source_responder_recipe_id = local.oracle_responder
  responder_rules {
    responder_rule_id = "MAKE_BUCKET_PRIVATE"
    details {
      is_enabled = true
    }
  }
  freeform_tags = local.tags
}

resource "oci_cloud_guard_target" "this" {
  compartment_id       = local.c.security
  display_name         = "oci-sec-${var.cloud_guard_target_compartment}-target"
  description          = "Custom detection + auto-remediation"
  target_resource_id   = local.c[var.cloud_guard_target_compartment]
  target_resource_type = "COMPARTMENT"

  target_detector_recipes {
    detector_recipe_id = oci_cloud_guard_detector_recipe.config.id
  }
  target_detector_recipes {
    detector_recipe_id = local.oracle_detector["OCI Activity Detector Recipe"][0]
  }
  target_detector_recipes {
    detector_recipe_id = local.oracle_detector["OCI Threat Detector Recipe"][0]
  }

  target_responder_recipes {
    responder_recipe_id = oci_cloud_guard_responder_recipe.this.id
    responder_rules {
      responder_rule_id = "MAKE_BUCKET_PRIVATE"
      details {
        mode = "AUTOACTION" # fix without waiting for a human
      }
    }
  }
  freeform_tags = local.tags
}

# ======================= 5.2 Security zone =======================
data "oci_cloud_guard_security_recipes" "all" {
  compartment_id = var.tenancy_ocid
  depends_on     = [oci_cloud_guard_cloud_guard_configuration.this]
}

# Blocks public subnets, public buckets, public DB access and storage without a vault key in
# oci-sec-workloads. OCI-SEC.09's default ADB goes to sandbox for this reason (review S15).
resource "oci_cloud_guard_security_zone" "workloads" {
  count                   = var.enable_security_zone ? 1 : 0
  compartment_id          = local.c.workloads
  display_name            = "oci-sec-workloads-zone"
  description             = "Maximum Security Recipe on production workloads"
  security_zone_recipe_id = local.max_recipe
  freeform_tags           = local.tags
}

# ======================= 5.3 Vulnerability Scanning =======================
resource "oci_identity_policy" "vss" {
  provider       = oci.home
  count          = var.enable_vss ? 1 : 0
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-vss-service-policy"
  description    = "Agent-based host scanning (Oracle's required statements)"
  statements = [
    "Allow service vulnerability-scanning-service to manage instances in tenancy",
    "Allow service vulnerability-scanning-service to read compartments in tenancy",
    "Allow service vulnerability-scanning-service to read vnics in tenancy",
    "Allow service vulnerability-scanning-service to read vnic-attachments in tenancy",
  ]
  freeform_tags = local.tags
}

resource "oci_vulnerability_scanning_host_scan_recipe" "this" {
  count          = var.enable_vss ? 1 : 0
  compartment_id = local.c.security
  display_name   = "oci-sec-host-scan"
  # Fixed (review S14): port scan levels are NONE, LIGHT and STANDARD. There's no "FULL".
  port_settings {
    scan_level = "STANDARD"
  }
  agent_settings {
    scan_level = "STANDARD"
    agent_configuration {
      vendor = "OCI"
      cis_benchmark_settings {
        scan_level = "MEDIUM"
      }
    }
  }
  schedule {
    type        = "WEEKLY"
    day_of_week = "SUNDAY"
  }
  freeform_tags = local.tags
  depends_on    = [oci_identity_policy.vss]
}

resource "oci_vulnerability_scanning_host_scan_target" "workloads" {
  for_each              = var.enable_vss ? toset(["workloads", "sandbox"]) : toset([])
  compartment_id        = local.c.security
  display_name          = "oci-sec-scan-${each.key}"
  description           = "Every instance in oci-sec-${each.key}"
  host_scan_recipe_id   = oci_vulnerability_scanning_host_scan_recipe.this[0].id
  target_compartment_id = local.c[each.key]
  freeform_tags         = local.tags
}

output "break_it" {
  value = "Make a bucket in oci-sec-${var.cloud_guard_target_compartment} public (console). Within ~15 minutes Cloud Guard raises a CRITICAL problem and the responder sets it back to private."
}

output "security_zone_recipe" {
  value = local.max_recipe
}
