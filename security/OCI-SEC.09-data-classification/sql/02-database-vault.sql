-- OCI-SEC.09 Database Vault (paid_private mode). Stops even ADMIN from reading HR data.
-- Not run against a live database. Follow the order: DV must be configured and enabled first,
-- which restarts the database. Run as ADMIN.

-- 1. Configure Database Vault with separate owner and account-manager users.
--    Replace the passwords: they are placeholders and must be changed before running.
CREATE USER dv_owner IDENTIFIED BY "Change_Me_Owner_1";
CREATE USER dv_acctmgr IDENTIFIED BY "Change_Me_AcctMgr_1";
EXEC DBMS_CLOUD_MACADM.CONFIGURE_DATABASE_VAULT('dv_owner', 'dv_acctmgr');
EXEC DBMS_CLOUD_MACADM.ENABLE_DATABASE_VAULT;
-- 2. Restart the database from the console (More actions > Restart), then check:
SELECT * FROM DBA_DV_STATUS;

-- 3. As dv_owner: a realm around the HR schema. Only the app account may use it.
BEGIN
  DBMS_MACADM.CREATE_REALM(
    realm_name    => 'AgbabuLLC HR Realm',
    description   => 'Protects AGBABULLC_HR from privileged users',
    enabled       => DBMS_MACUTL.G_YES,
    audit_options => DBMS_MACUTL.G_REALM_AUDIT_FAIL,
    realm_type    => 1);  -- mandatory realm: blocks object owners and system privileges alike
  DBMS_MACADM.ADD_OBJECT_TO_REALM('AgbabuLLC HR Realm', 'AGBABULLC_HR', '%', '%');
END;
/
-- 4. Test as ADMIN: this should now fail with ORA-01031 / ORA-47401.
-- SELECT * FROM agbabullc_hr.employees;
