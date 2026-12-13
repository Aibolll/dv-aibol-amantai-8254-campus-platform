-- Career Fair Booths (dv-aibol-amantai-8254): password policy and least-privilege accounts.
-- Run as root by the Job dv-aibol-amantai-8254-mysql-init (k8s/mysql/init-job.yaml).
-- Idempotent: safe to re-run, also after a password rotation in Secrets Manager.
--
-- Passwords are NOT in this file. The Job reads them from the Kubernetes Secret
-- (synced from AWS Secrets Manager) and sends them on stdin as hex, before this file:
--   SET @admin_pw = ..., @app_rw_pw = ..., @app_ro_pw = ..., @backup_pw = ...;
-- so they never appear in git, in command-line arguments or in logs.
-- The Job installs component_validate_password first (INSTALL COMPONENT has no IF NOT EXISTS).

-- 1. Password policy (variant: min length 16, mixed case 1, number 1, symbol NOT required).
--    SET PERSIST survives restarts (stored in mysqld-auto.cnf on the PVC).
SET PERSIST validate_password.policy = 'MEDIUM';
SET PERSIST validate_password.length = 16;
SET PERSIST validate_password.mixed_case_count = 1;
SET PERSIST validate_password.number_count = 1;
SET PERSIST validate_password.special_char_count = 0;
SET PERSIST validate_password.check_user_name = ON;

-- 2. Accounts. Host '10.42.%' = k3s pod network only (no other host can log in);
--    port 3306 is reachable only inside the cluster (ClusterIP + NetworkPolicy).
--    CREATE ... IF NOT EXISTS + ALTER keeps the password in sync with Secrets Manager.
--    QUOTE() escapes the value safely; the statement goes through PREPARE so it is not echoed.
SET @host = '10.42.%';

SET @s = CONCAT('CREATE USER IF NOT EXISTS ''admin''@', QUOTE(@host), ' IDENTIFIED BY ', QUOTE(@admin_pw));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
SET @s = CONCAT('ALTER USER ''admin''@', QUOTE(@host), ' IDENTIFIED BY ', QUOTE(@admin_pw));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @s = CONCAT('CREATE USER IF NOT EXISTS ''app_rw''@', QUOTE(@host), ' IDENTIFIED BY ', QUOTE(@app_rw_pw));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
SET @s = CONCAT('ALTER USER ''app_rw''@', QUOTE(@host), ' IDENTIFIED BY ', QUOTE(@app_rw_pw));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @s = CONCAT('CREATE USER IF NOT EXISTS ''app_ro''@', QUOTE(@host), ' IDENTIFIED BY ', QUOTE(@app_ro_pw));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
SET @s = CONCAT('ALTER USER ''app_ro''@', QUOTE(@host), ' IDENTIFIED BY ', QUOTE(@app_ro_pw));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @s = CONCAT('CREATE USER IF NOT EXISTS ''backup''@', QUOTE(@host), ' IDENTIFIED BY ', QUOTE(@backup_pw));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
SET @s = CONCAT('ALTER USER ''backup''@', QUOTE(@host), ' IDENTIFIED BY ', QUOTE(@backup_pw));
PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;

SET @s = NULL; SET @admin_pw = NULL; SET @app_rw_pw = NULL; SET @app_ro_pw = NULL; SET @backup_pw = NULL;

-- 3. Privileges, only on the application schema career_fair, never WITH GRANT OPTION.
--    admin : schema owner, DDL (create/alter/drop tables, indexes, views) + data access for migrations
--    app_rw: DML only (no CREATE/ALTER/DROP)  -> used by the app
--    app_ro: SELECT only                      -> Grafana / reporting
--    backup: SELECT, SHOW VIEW, TRIGGER       -> mysqldump --single-transaction --no-tablespaces
--            (no write, no PROCESS/RELOAD, no LOCK TABLES needed with --single-transaction)
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, DROP, INDEX, REFERENCES, CREATE VIEW, SHOW VIEW
  ON career_fair.* TO 'admin'@'10.42.%';
GRANT SELECT, INSERT, UPDATE, DELETE ON career_fair.* TO 'app_rw'@'10.42.%';
GRANT SELECT ON career_fair.* TO 'app_ro'@'10.42.%';
GRANT SELECT, SHOW VIEW, TRIGGER ON career_fair.* TO 'backup'@'10.42.%';

FLUSH PRIVILEGES;
