output "drg_id" {
  value = oci_core_drg.shared.id
}

output "prod_vcn_id" {
  value = oci_core_vcn.prod.id
}

output "nonprod_vcn_id" {
  value = oci_core_vcn.nonprod.id
}

output "prod_subnets" {
  value = {
    web = oci_core_subnet.prod_web.id
    app = oci_core_subnet.prod_app.id
    db  = oci_core_subnet.prod_db.id
  }
}

output "prod_nsgs" {
  value = {
    web = oci_core_network_security_group.web.id
    app = oci_core_network_security_group.app.id
    db  = oci_core_network_security_group.db.id
  }
}
