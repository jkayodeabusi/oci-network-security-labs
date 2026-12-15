variable "parent_compartment_ocid" {
  type    = string
  default = null
}

variable "alert_email" {
  type        = string
  default     = ""
  description = "Security alerts go here. OCI sends a confirmation link first."
}

variable "enable_logging_analytics" {
  type        = bool
  default     = false
  description = "Send audit + flow logs to Logging Analytics (onboard it first: Observability > Logging Analytics). Check its pricing page."
}

locals {
  parent   = coalesce(var.parent_compartment_ocid, var.tenancy_ocid)
  tags     = { Project = "oci-sec-portfolio", Lab = "OCI-SEC.06" }
  c        = { for x in data.oci_identity_compartments.sec.compartments : trimprefix(x.name, "oci-sec-") => x.id }
  spoke_id = one(data.oci_core_vcns.spoke.virtual_networks[*].id)
  subnets  = { for s in data.oci_core_subnets.spoke.subnets : trimprefix(s.display_name, "oci-sec-spoke-") => s.id }
  ns       = data.oci_objectstorage_namespace.this.namespace
}

data "oci_identity_compartments" "sec" {
  compartment_id = local.parent
  filter {
    name   = "name"
    values = ["oci-sec-security", "oci-sec-network"]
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

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

# ======================= 6.1 Log collection =======================
# Fixed (review S17): audit is always on (_Audit). It isn't a service log to enable. Flow logs are.
resource "oci_logging_log_group" "sec" {
  compartment_id = local.c.security
  display_name   = "oci-sec-security-logs"
  description    = "Flow logs and other service logs for security operations"
  freeform_tags  = local.tags
}

resource "oci_logging_log" "flow" {
  for_each     = local.subnets
  display_name = "oci-sec-spoke-${each.key}-flow"
  log_group_id = oci_logging_log_group.sec.id
  log_type     = "SERVICE"
  configuration {
    source {
      category    = "all"
      resource    = each.value
      service     = "flowlogs"
      source_type = "OCISERVICE"
    }
  }
  is_enabled         = true
  retention_duration = 90
  freeform_tags      = local.tags
}

# Archive flow logs next to the audit export (OCI-SEC.01's bucket policy already admits
# connectors in oci-sec-security).
resource "oci_sch_service_connector" "flow_archive" {
  compartment_id = local.c.security
  display_name   = "oci-sec-flow-archive"
  source {
    kind = "logging"
    log_sources {
      compartment_id = local.c.security
      log_group_id   = oci_logging_log_group.sec.id
    }
  }
  target {
    kind                       = "objectStorage"
    namespace                  = local.ns
    bucket                     = "oci-sec-audit-logs"
    object_name_prefix         = "logs/"
    batch_rollover_size_in_mbs = 100
    batch_rollover_time_in_ms  = 60000
  }
  freeform_tags = local.tags
}

# ======================= 6.2 Alerting =======================
# IAM events are emitted in the home region, so the topic and rules live there.
resource "oci_ons_notification_topic" "alerts" {
  provider       = oci.home
  compartment_id = local.c.security
  name           = "oci-sec-security-alerts"
  description    = "CIS-style security notifications"
  freeform_tags  = local.tags
}

resource "oci_ons_subscription" "email" {
  provider       = oci.home
  count          = var.alert_email != "" ? 1 : 0
  compartment_id = local.c.security
  topic_id       = oci_ons_notification_topic.alerts.id
  protocol       = "EMAIL"
  endpoint       = var.alert_email
}

# Fixed (review S18): the doc alarmed on metrics that don't exist. CIS uses Events rules.
locals {
  idcp = "com.oraclecloud.identitycontrolplane"
  event_rules = {
    iam-policy-changes = {
      desc  = "CIS 4.7: IAM policy created, updated or deleted"
      types = ["${local.idcp}.createpolicy", "${local.idcp}.updatepolicy", "${local.idcp}.deletepolicy"]
    }
    iam-group-changes = {
      desc  = "CIS 4.6: group created/changed/deleted or membership changed"
      types = ["${local.idcp}.creategroup", "${local.idcp}.updategroup", "${local.idcp}.deletegroup", "${local.idcp}.addusertogroup", "${local.idcp}.removeuserfromgroup"]
    }
    idp-changes = {
      desc  = "CIS 4.4/4.5: identity provider or group mapping changed"
      types = ["${local.idcp}.createidentityprovider", "${local.idcp}.updateidentityprovider", "${local.idcp}.deleteidentityprovider", "${local.idcp}.createidpgroupmapping", "${local.idcp}.updateidpgroupmapping", "${local.idcp}.deleteidpgroupmapping"]
    }
    vault-key-deletion = {
      desc  = "A Vault key or vault was scheduled for deletion"
      types = ["com.oraclecloud.kms.keymanagement.schedulekeydeletion.begin", "com.oraclecloud.kms.keymanagement.schedulevaultdeletion.begin"]
    }
    network-gateway-changes = {
      desc  = "CIS 4.12-4.15: gateways, security lists, NSGs, route tables changed"
      types = ["com.oraclecloud.virtualnetwork.createinternetgateway", "com.oraclecloud.virtualnetwork.deleteinternetgateway", "com.oraclecloud.virtualnetwork.updatesecuritylist", "com.oraclecloud.virtualnetwork.updatenetworksecuritygroupsecurityrules", "com.oraclecloud.virtualnetwork.updateroutetable"]
    }
  }
}

resource "oci_events_rule" "sec" {
  provider       = oci.home
  for_each       = local.event_rules
  compartment_id = var.tenancy_ocid # root: catches events from every compartment
  display_name   = "oci-sec-${each.key}"
  description    = each.value.desc
  is_enabled     = true
  condition      = jsonencode({ eventType = each.value.types })
  actions {
    actions {
      action_type = "ONS"
      is_enabled  = true
      topic_id    = oci_ons_notification_topic.alerts.id
    }
  }
  freeform_tags = local.tags
}

# Write calls made directly in the root compartment (CIS: nothing should live there).
resource "oci_identity_policy" "sch_to_ons" {
  provider       = oci.home
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-sch-to-ons"
  description    = "Lets security connectors publish to the alert topic"
  statements = [
    "Allow any-user to use ons-topics in compartment id ${local.c.security} where all {request.principal.type='serviceconnector', request.principal.compartment.id='${local.c.security}'}",
  ]
  freeform_tags = local.tags
}

resource "oci_sch_service_connector" "root_writes" {
  provider       = oci.home
  compartment_id = local.c.security
  display_name   = "oci-sec-root-write-alerts"
  description    = "Create/update/delete calls in the root compartment > alert topic"
  source {
    kind = "logging"
    log_sources {
      compartment_id = var.tenancy_ocid
      log_group_id   = "_Audit" # root only, no sub-compartments
    }
  }
  tasks {
    kind      = "logRule"
    condition = "data.request.action = 'POST' or data.request.action = 'PUT' or data.request.action = 'PATCH' or data.request.action = 'DELETE'"
  }
  target {
    kind                       = "notifications"
    topic_id                   = oci_ons_notification_topic.alerts.id
    enable_formatted_messaging = true
  }
  freeform_tags = local.tags
  depends_on    = [oci_identity_policy.sch_to_ons]
}

# ======================= 6.3 Logging Analytics (optional) =======================
resource "oci_log_analytics_log_analytics_log_group" "sec" {
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = local.c.security
  namespace      = local.ns
  display_name   = "oci-sec-soc"
  description    = "Audit and flow logs for hunting (OCI-SEC.06, .10)"
}

resource "oci_identity_policy" "sch_to_la" {
  provider       = oci.home
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = var.tenancy_ocid
  name           = "oci-sec-sch-to-la"
  description    = "Lets security connectors upload to Logging Analytics"
  statements = [
    "Allow any-user to {LOG_ANALYTICS_LOG_GROUP_UPLOAD_LOGS} in compartment id ${local.c.security} where all {request.principal.type='serviceconnector', request.principal.compartment.id='${local.c.security}'}",
  ]
  freeform_tags = local.tags
}

resource "oci_sch_service_connector" "to_la" {
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = local.c.security
  display_name   = "oci-sec-logs-to-la"
  source {
    kind = "logging"
    log_sources {
      compartment_id = var.tenancy_ocid
      log_group_id   = "_Audit_Include_Subcompartment"
    }
    log_sources {
      compartment_id = local.c.security
      log_group_id   = oci_logging_log_group.sec.id
    }
  }
  target {
    kind         = "loggingAnalytics"
    log_group_id = oci_log_analytics_log_analytics_log_group.sec[0].id
  }
  freeform_tags = local.tags
  depends_on    = [oci_identity_policy.sch_to_la]
}

output "topic_id" {
  value = oci_ons_notification_topic.alerts.id
}

output "test_alert" {
  value = "Create and delete a throwaway policy in any compartment: the oci-sec-iam-policy-changes email arrives within a minute or two."
}
