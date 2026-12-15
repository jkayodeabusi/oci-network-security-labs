variable "compartment_ocid" {
  type = string
}

variable "home_region" {
  type        = string
  description = "Home region: IAM policies are created there."
}

variable "flow_log_retention_days" {
  type    = number
  default = 30 # 30-day steps up to 180
}

variable "enable_logging_analytics" {
  type        = bool
  default     = false
  description = "Onboard Logging Analytics (tenancy-wide setting) and stream the flow logs into it. Check its pricing page first."
}

variable "la_already_onboarded" {
  type    = bool
  default = false
}

locals {
  tags        = { Project = "oci-net-portfolio", Lab = "OCI-NET.06" }
  prod_vcn_id = one(data.oci_core_vcns.prod.virtual_networks[*].id)
  subnet      = { for s in data.oci_core_subnets.prod.subnets : trimprefix(s.display_name, "oci-net-prod-") => s.id }
}

data "oci_core_vcns" "prod" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-prod-vcn"
}

data "oci_core_subnets" "prod" {
  compartment_id = var.compartment_ocid
  vcn_id         = local.prod_vcn_id
}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.tenancy_ocid
}

# ---------- 6.1 Flow logs (ACCEPT and REJECT) on every prod subnet ----------
resource "oci_logging_log_group" "flow" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-flow-logs"
  description    = "VCN flow logs for the network portfolio"
  freeform_tags  = local.tags
}

resource "oci_logging_log" "flow" {
  for_each     = local.subnet
  display_name = "oci-net-prod-${each.key}-flow"
  log_group_id = oci_logging_log_group.flow.id
  log_type     = "SERVICE"
  configuration {
    source {
      category    = "all" # both accepted and rejected flows
      resource    = each.value
      service     = "flowlogs"
      source_type = "OCISERVICE"
    }
  }
  is_enabled         = true
  retention_duration = var.flow_log_retention_days
  freeform_tags      = local.tags
}

# ---------- 6.2 The diagnostic sequence as saved Path Analyzer tests ----------
locals {
  paths = {
    "1 web-to-app-8080 (expect allowed: NSG web>app)" = ["10.0.0.10", "10.0.1.10", 8080]
    "2 app-to-db-1521 (expect allowed: NSG app>db)"   = ["10.0.1.10", "10.0.2.10", 1521]
    "3 web-to-db-1521 (expect denied: db NSG)"        = ["10.0.0.10", "10.0.2.10", 1521]
    "4 app-to-internet-443 (expect allowed via NAT)"  = ["10.0.1.10", "8.8.8.8", 443]
    "5 db-to-internet-443 (expect denied: no route)"  = ["10.0.2.10", "8.8.8.8", 443]
  }
}

resource "oci_vn_monitoring_path_analyzer_test" "diag" {
  for_each       = local.paths
  compartment_id = var.compartment_ocid
  display_name   = each.key
  protocol       = 6
  source_endpoint {
    type    = "IP_ADDRESS"
    address = each.value[0]
  }
  destination_endpoint {
    type    = "IP_ADDRESS"
    address = each.value[1]
  }
  protocol_parameters {
    type             = "TCP"
    destination_port = each.value[2]
  }
  freeform_tags = local.tags
}

# ---------- 6.4 Logging Analytics (optional) ----------
resource "oci_log_analytics_namespace" "this" {
  count          = var.enable_logging_analytics && !var.la_already_onboarded ? 1 : 0
  compartment_id = var.tenancy_ocid
  namespace      = data.oci_objectstorage_namespace.this.namespace
  is_onboarded   = true
}

resource "oci_log_analytics_log_analytics_log_group" "flow" {
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = var.compartment_ocid
  namespace      = data.oci_objectstorage_namespace.this.namespace
  display_name   = "oci-net-flow-la"
  description    = "Flow logs for threat-hunting queries"
  depends_on     = [oci_log_analytics_namespace.this]
}

resource "oci_sch_service_connector" "flow_to_la" {
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-flow-to-la"
  source {
    kind = "logging"
    log_sources {
      compartment_id = var.compartment_ocid
      log_group_id   = oci_logging_log_group.flow.id
    }
  }
  target {
    kind         = "loggingAnalytics"
    log_group_id = oci_log_analytics_log_analytics_log_group.flow[0].id
  }
  depends_on    = [oci_identity_policy.sch_to_la]
  freeform_tags = local.tags
}

resource "oci_identity_policy" "sch_to_la" {
  provider       = oci.home
  count          = var.enable_logging_analytics ? 1 : 0
  compartment_id = var.compartment_ocid
  name           = "oci-net-sch-flow-to-la"
  description    = "Lets the connector upload flow logs to Logging Analytics"
  statements = [
    "Allow any-user to {LOG_ANALYTICS_LOG_GROUP_UPLOAD_LOGS} in compartment id ${var.compartment_ocid} where all {request.principal.type='serviceconnector', request.principal.compartment.id='${var.compartment_ocid}'}",
  ]
}

output "path_analyzer_tests" {
  value = { for k, t in oci_vn_monitoring_path_analyzer_test.diag : k => t.id }
}

output "flow_log_group_id" {
  value = oci_logging_log_group.flow.id
}
