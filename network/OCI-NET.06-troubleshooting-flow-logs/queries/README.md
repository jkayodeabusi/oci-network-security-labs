# Saved searches for OCI-NET.06

Paste each `.ql` file into **Observability & Management → Logging Analytics → Log Explorer**, set the time range given in its comment, run it, then **Actions → Save as**. Leave out the `#` comment lines when you paste.

These queries weren't run against a live tenancy. The field names (`Action`, `Source IP`, `Destination Port`) follow the *OCI VCN Flow Unified Schema Logs* source. Check them against the **Fields** panel after your first flow logs arrive, and check whether `Action` shows `reject` or `REJECT`.
