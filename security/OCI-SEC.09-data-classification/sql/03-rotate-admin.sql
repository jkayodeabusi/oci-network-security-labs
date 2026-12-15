-- Rotate the ADMIN password after the lab, so the value in the Terraform state is dead.
-- Pick a new password (12-30 chars, upper, lower, number; no double quotes; not "admin").
ALTER USER admin IDENTIFIED BY "<new password>";
