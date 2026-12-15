# Successful IAM policy or group-membership changes, per principal (last 24 h).
# Fixed: bin() isn't a Logging Analytics command; timestats/stats replace it. Event names here are
# the API operation names as the OCI Audit Logs source shows them; check the Fields panel.
'Log Source' = 'OCI Audit Logs' and 'Event Name' in (CreatePolicy, UpdatePolicy, AddUserToGroup, CreateIdpGroupMapping, UpdateIdpGroupMapping) and Status = 200
| stats count as Changes by 'User Name', 'Event Name', 'Resource Name'
| sort -Changes
