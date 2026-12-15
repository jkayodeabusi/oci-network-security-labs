variable "compartment_ocid" {
  type = string
}

variable "remove_after" {
  type        = string
  default     = "2027-01-31"
  description = "Date the temporary migration VPN must be gone. Tagged on every temporary resource."
}

# Phase 1: temporary migration tunnel (static routing, separate from OCI-NET.02's BGP VPN).
# Review N25: it gets its own CPE object; OCI may refuse a second IPSec on the same CPE + DRG.
variable "enable_migration_vpn" {
  type    = bool
  default = false
}

variable "migration_cpe_ip" {
  type        = string
  default     = "203.0.113.2" # TEST-NET-3 placeholder: the tunnels stay DOWN
  description = "Public IP of the on-prem device used only for the migration."
}

variable "migration_static_routes" {
  type    = list(string)
  default = ["192.168.50.0/24"]
}

variable "alert_topic_name" {
  type    = string
  default = "oci-net-alerts" # from OCI-NET.09
}

locals {
  tags      = { Project = "oci-net-portfolio", Lab = "OCI-NET.10" }
  temp_tags = merge(local.tags, { Temporary = "true", RemoveAfter = var.remove_after, Purpose = "migration" })
  drg_id    = one(data.oci_core_drgs.shared.drgs[*].id)
  topic_id  = one(data.oci_ons_notification_topics.alerts.notification_topics[*].topic_id)
  lb_id     = one(data.oci_load_balancer_load_balancers.prod.load_balancers[*].id)
}

data "oci_core_drgs" "shared" {
  compartment_id = var.compartment_ocid
  filter {
    name   = "display_name"
    values = ["oci-net-shared-drg"]
  }
}

data "oci_ons_notification_topics" "alerts" {
  compartment_id = var.compartment_ocid
  name           = var.alert_topic_name
}

data "oci_load_balancer_load_balancers" "prod" {
  compartment_id = var.compartment_ocid
  display_name   = "oci-net-prod-lb"
}

data "oci_core_cpe_device_shapes" "all" {}

# ======================= Phase 1: temporary migration VPN =======================
resource "oci_core_cpe" "migration" {
  count               = var.enable_migration_vpn ? 1 : 0
  compartment_id      = var.compartment_ocid
  display_name        = "oci-net-migration-cpe"
  ip_address          = var.migration_cpe_ip
  cpe_device_shape_id = one([for s in data.oci_core_cpe_device_shapes.all.cpe_device_shapes : s.cpe_device_shape_id if s.cpe_device_info[0].vendor == "Libreswan"])
  freeform_tags       = local.temp_tags
}

resource "oci_core_ipsec" "migration" {
  count          = var.enable_migration_vpn ? 1 : 0
  compartment_id = var.compartment_ocid
  cpe_id         = oci_core_cpe.migration[0].id
  drg_id         = local.drg_id
  display_name   = "oci-net-migration-vpn"
  static_routes  = var.migration_static_routes
  freeform_tags  = local.temp_tags
}

# ======================= Phase 2-3: validation gates =======================
# The doc's validation gates (step 70) were things to eyeball on a chart. Here they are alarms;
# scripts/cutover-check.sh reads their state before each phase.
locals {
  gates = merge(
    {
      gate-lb-backends-healthy = {
        ns    = "oci_lbaas"
        query = "UnHealthyBackendServers[1m]{resourceId = \"${coalesce(local.lb_id, "none")}\"}.max() > 0"
        body  = "GATE: a backend is unhealthy. Do not move DNS."
      }
      gate-lb-5xx-rate = {
        ns    = "oci_lbaas"
        query = "HttpResponses5xx[5m]{resourceId = \"${coalesce(local.lb_id, "none")}\"}.sum() > 5"
        body  = "GATE: 5xx responses above 5 in 5 minutes. Roll DNS back to on-prem."
      }
      gate-lb-p95-latency = {
        ns    = "oci_lbaas"
        query = "BackendTimeFirstByte[5m]{resourceId = \"${coalesce(local.lb_id, "none")}\"}.percentile(0.95) > 800"
        body  = "GATE: p95 time to first byte above 800 ms."
      }
    },
    var.enable_migration_vpn ? {
      gate-migration-tunnel = {
        ns    = "oci_vpn"
        query = "TunnelState[1m]{parentResourceId = \"${oci_core_ipsec.migration[0].id}\"}.max() == 0"
        body  = "GATE: migration tunnel down. Data sync has stopped."
      }
    } : {}
  )
}

resource "oci_monitoring_alarm" "gate" {
  for_each              = local.lb_id == null ? {} : local.gates
  compartment_id        = var.compartment_ocid
  metric_compartment_id = var.compartment_ocid
  display_name          = "oci-net-${each.key}"
  namespace             = each.value.ns
  query                 = each.value.query
  severity              = "CRITICAL"
  body                  = each.value.body
  pending_duration      = "PT1M"
  is_enabled            = true
  destinations          = local.topic_id == null ? [] : [local.topic_id]
  freeform_tags         = local.tags
}

output "cutover_plan" {
  value = [
    "T-7d : OCI-NET.05 www_ttl = 60 (wait out the old TTL before T-0)",
    "T-1d : OCI-NET.05 www_override_ip = <on-prem IP> and confirm all gates are OK (scripts/cutover-check.sh)",
    "T-0  : OCI-NET.05 www_override_ip = \"\" (www now answers with the OCI load balancer)",
    "T+1h : any gate FIRING -> set www_override_ip back to the on-prem IP (rollback is one apply)",
    "T+7d : OCI-NET.05 www_ttl = 300; OCI-NET.10 enable_migration_vpn = false (before ${var.remove_after})",
  ]
}

output "alarm_ids" {
  value = { for k, a in oci_monitoring_alarm.gate : k => a.id }
}
