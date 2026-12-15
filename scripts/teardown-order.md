# Teardown order

Later projects depend on earlier ones (looked up by name, and a few switches set on earlier
projects). Destroy in reverse, and undo the switches first, so nothing is left pointing at a
resource that is gone.

## Network portfolio

| Step | Do |
|---|---|
| 1 | OCI-NET.05: set `www_ttl = 300`, `www_override_ip = ""`, `forwarding_rules = []` → apply (undoes OCI-NET.08 / .10 changes) |
| 2 | `terraform destroy` in OCI-NET.10, .09, .08 |
| 3 | OCI-NET.03: `extra_hub_to_drg_cidrs = []` → apply; then destroy OCI-NET.07 |
| 4 | destroy OCI-NET.06, OCI-NET.05 |
| 5 | OCI-NET.03: `next_hop_ip = "10.100.0.10"`, `deploy_router_vm = true` → apply (only if the firewall was used); OCI-NET.01: `zpr_vcn_value = ""` → apply |
| 6 | destroy OCI-NET.04 (turns ZPR off unless `enable_zpr_configuration = false`) |
| 7 | destroy OCI-NET.03, OCI-NET.02 (OCI-NET.01: `route_onprem_via_drg = false` → apply), OCI-NET.01 |

## Security portfolio

| Step | Do |
|---|---|
| 1 | OCI-SEC.10: delete the evidence bucket's retention rule in the console (allowed while unlocked), empty it, destroy |
| 2 | OCI-SEC.01: `audit_retention_days = 0` → apply; destroy OCI-SEC.09 |
| 3 | OCI-SEC.02: `zpr_attributes = false` → apply; destroy OCI-SEC.08 |
| 4 | destroy OCI-SEC.07 (read-only, nothing to remove), OCI-SEC.06 |
| 5 | destroy OCI-SEC.05 (security zone first; Cloud Guard is disabled if this project enabled it) |
| 6 | OCI-SEC.01: `audit_bucket_kms_key_id = null` → apply; destroy OCI-SEC.04 (keys and vault go to *Pending deletion*, 7–30 days) |
| 7 | destroy OCI-SEC.03, OCI-SEC.02 |
| 8 | empty `oci-sec-audit-logs` (Object storage → bucket → select all → delete), destroy OCI-SEC.01 |

## Check nothing is left billing

Console → **Search → Advanced resource query**:

```
query all resources where (freeformTags.key = 'Project' && (freeformTags.value = 'oci-net-portfolio' || freeformTags.value = 'oci-sec-portfolio'))
```

Anything still listed after teardown (other than keys/vaults pending deletion) is a leftover.
