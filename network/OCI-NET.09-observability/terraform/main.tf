variable "compartment_ocid" {
  type = string
}

variable "home_region" {
  type        = string
  description = "Home region: IAM policies are created there."
}

variable "alert_email" {
  type        = string
  default     = ""
  description = "Gets alarm notifications. OCI emails a confirmation link first; nothing arrives until it is clicked."
}

variable "enable_logging_analytics" {
  type        = bool
  default     = false
  description = "Stream hub flow logs (and firewall logs, if OCI-NET.04's firewall exists) to Logging Analytics. Onboard it in OCI-NET.06 first."
}

variable "include_firewall_logs" {
  type    = bool
  default = false
}

locals {
  tags            = { Project = "oci-net-portfolio", Lab = "OCI-NET.09" }
  hub_vcn_id      = one(data.oci_core_vcns.hub.virtual_networks[*].id)
  hub_fw_subnet   = one(data.oci_core_subnets.hub_fw.subnets[*].id)
  flow_log_group  = one(data.oci_logging_log_groups.flow.log_groups[*].id)
  fw_log_group_id = var.include_firewall_logs ? one(data.oci_logging_log_groups.fw[0].log_groups[*].id) : null
}

data "oci_core_vcns" "hub" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-hub"
}

data "oci_core_subnets" "hub_fw" {
  compartment_id = var.compartment_ocid
  vcn_id         = local.hub_vcn_id
  display_name   = "oci-net-hub-fw-subnet"
}

# OCI-NET.06 log group; this lab adds the hub subnet's flow log to it.
data "oci_logging_log_groups" "flow" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-flow-logs"
}

data "oci_logging_log_groups" "fw" {
  count          = var.include_firewall_logs ? 1 : 0
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-fw-logs"
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

# ======================= 9.1 Hub visibility =======================
# Fixed (review N22): flow logs can't be enabled on a DRG. Transit traffic is seen on the hub's
# inspection subnet, where every spoke-to-spoke and spoke-to-internet flow passes.
resource "oci_logging_log" "hub_fw_flow" {
  display_name = "oci-net-hub-fw-subnet-flow"
  log_group_id = local.flow_log_group
  log_type     = "SERVICE"
  configuration {
    source {
      category    = "all"
      resource    = local.hub_fw_subnet
      service     = "flowlogs"
      source_type = "OCISERVICE"
    }
  }
  is_enabled         = true
  retention_duration = 30
  freeform_tags      = local.tags
}

resource "oci_log_analytics_log_analytics_log_group" "net" {
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = var.compartment_ocid
  namespace      = data.oci_objectstorage_namespace.this.namespace
  display_name   = "oci-net-observability-la"
  description    = "Hub flow logs and firewall logs"
}

resource "oci_sch_service_connector" "to_la" {
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-hub-to-la"
  source {
    kind = "logging"
    log_sources {
      compartment_id = var.compartment_ocid
      log_group_id   = local.flow_log_group
      log_id         = oci_logging_log.hub_fw_flow.id
    }
    dynamic "log_sources" {
      for_each = var.include_firewall_logs ? [1] : []
      content {
        compartment_id = var.compartment_ocid
        log_group_id   = local.fw_log_group_id
      }
    }
  }
  target {
    kind         = "loggingAnalytics"
    log_group_id = oci_log_analytics_log_analytics_log_group.net[0].id
  }
  depends_on    = [oci_identity_policy.sch_to_la]
  freeform_tags = local.tags
}

resource "oci_identity_policy" "sch_to_la" {
  provider       = oci.home
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = var.compartment_ocid
  name           = "oci-net-sch-hub-to-la"
  description    = "Lets the connector upload to Logging Analytics"
  statements = [
    "Allow any-user to {LOG_ANALYTICS_LOG_GROUP_UPLOAD_LOGS} in compartment id ${var.compartment_ocid} where all {request.principal.type='serviceconnector', request.principal.compartment.id='${var.compartment_ocid}'}",
  ]
}

# ======================= 9.2 Alarms =======================
resource "oci_ons_notification_topic" "net" {
  compartment_id = var.compartment_ocid
  name           = "oci-net-alerts"
  description    = "Network portfolio alarms"
  freeform_tags  = local.tags
}

resource "oci_ons_subscription" "email" {
  count          = var.alert_email != "" ? 1 : 0
  compartment_id = var.compartment_ocid
  topic_id       = oci_ons_notification_topic.net.id
  protocol       = "EMAIL"
  endpoint       = var.alert_email
}

locals {
  alarms = {
    vpn-tunnel-down = {
      ns    = "oci_vpn"
      query = "TunnelState[1m].max() == 0"
      sev   = "CRITICAL"
      body  = "An IPSec tunnel is down (OCI-NET.02). Check the CPE and IKE/BGP state; the second tunnel should carry traffic."
    }
    lb-unhealthy-backends = {
      ns    = "oci_lbaas"
      query = "UnHealthyBackendServers[1m].max() > 0"
      sev   = "CRITICAL"
      body  = "A load balancer backend failed its health check (OCI-NET.05)."
    }
    lb-5xx = {
      ns    = "oci_lbaas"
      query = "HttpResponses5xx[5m].sum() > 10"
      sev   = "WARNING"
      body  = "More than 10 5xx responses in 5 minutes."
    }
    nlb-unhealthy-backends = {
      ns    = "oci_nlb"
      query = "UnHealthyBackendServers[1m].max() > 0"
      sev   = "CRITICAL"
      body  = "A network load balancer backend failed its health check (OCI-NET.05)."
    }
  }
}

# Fixed (review N23): tunnel flapping shows in the oci_vpn TunnelState metric, not in audit
# events (audit records API calls). The LB/NLB alarms use metrics from oci_lbaas and oci_nlb.
resource "oci_monitoring_alarm" "net" {
  for_each              = local.alarms
  compartment_id        = var.compartment_ocid
  metric_compartment_id = var.compartment_ocid
  display_name          = "oci-net-${each.key}"
  namespace             = each.value.ns
  query                 = each.value.query
  severity              = each.value.sev
  body                  = each.value.body
  pending_duration      = "PT5M"
  is_enabled            = true
  destinations          = [oci_ons_notification_topic.net.id]
  message_format        = "ONS_OPTIMIZED"
  freeform_tags         = local.tags
}

output "alarms" {
  value = { for k, a in oci_monitoring_alarm.net : k => a.id }
}

output "path_tests" {
  value = "Run ../scripts/run-path-tests.sh <compartment_ocid> to re-run every saved Path Analyzer test and print the verdicts."
}
