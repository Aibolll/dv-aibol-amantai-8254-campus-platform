# ADR 0005: Secret rotation (demo on the MySQL `backup` password, runbook for `app_rw`)

- Status: accepted
- Date: 2026-12-14
- Variant: dv-aibol-amantai-8254 (secrets in AWS Secrets Manager, delivered by `ops/sync_secrets.sh`)

## Context
All secrets live in AWS Secrets Manager under `dv-aibol-amantai-8254/*`. Terraform generates the first
value (`random_password`, no symbol, length 24 / 48) and has `ignore_changes = [secret_string]` on the
secret version, so a normal `terraform apply` never overwrites a value. Kubernetes Secrets are
copies made by `ops/sync_secrets.sh` on the node (instance role, values only in shell variables and
`/dev/fd`, lengths printed). The assignment asks for a rotation demo: change one secret in the
secret manager, it reaches the workload, the service keeps working.

## Decision
**Rotate the `backup` account first** (`dv-aibol-amantai-8254/mysql-backup-password`):
- the only consumer is the daily CronJob, which reads the Secret at pod start: no running pod has to
  be restarted, the app (`app_rw`) and Grafana (`app_ro`) are not affected, zero user impact;
- it still exercises the whole chain: Secrets Manager → K8s Secret → MySQL account → consumer.

**Procedure** (each step leaves the system working):
1. New value in Secrets Manager (plan shown and approved first):
   `terraform apply -replace='random_password.secret["mysql-backup-password"]'
   -replace='aws_secretsmanager_secret_version.secret["mysql-backup-password"]'`.
   Both addresses are needed: because of `ignore_changes`, replacing only `random_password` would
   create a new value that never reaches Secrets Manager.
2. `ops/rotate_backup_password.sh` (one SSM session on the node):
   - keeps the old value from the K8s Secret in a shell variable;
   - exits with 3 if Secrets Manager still holds the same value;
   - syncs the Secrets;
   - re-runs the init Job, which runs `ALTER USER 'backup'` with the new value (the other accounts
     get their unchanged values; MySQL is not restarted);
   - logs in from an app pod with the old value (must be **rejected, 1045**) and with the new one
     (must be **accepted**). Only the results are printed.
3. `ops/backup.sh`: the next dump runs with the new password; `ops/healthcheck.sh` is all OK.

Short window: between step 1 and step 2 the CronJob would still use the old (valid) password, so
there is no failure window unless step 2 is half-done. The schedule (04:53 UTC) is far from working
hours anyway.

## Runbook: the `app_rw` password leaked
The app connects as `app_rw` through `DB_PASSWORD_FILE`. Steps:
1. Contain: if abuse is suspected, check `SELECT user, host FROM information_schema.processlist`.
   The account only works from `10.42.%` (pod network) and 3306 is not reachable from outside
   (evidence 22), so a leaked password alone is not usable from the internet.
2. New value in Secrets Manager: the same `-replace` pair for `mysql-app-rw-password` (approved plan).
3. `ops/sync_secrets.sh`: updates `dv-aibol-amantai-8254-mysql` and `dv-aibol-amantai-8254-app-secrets`.
4. Re-run the init Job: `ALTER USER 'app_rw'`. From this moment **new** DB connections with the old
   password fail; connections already open in the pool keep working.
5. `kubectl rollout restart deploy/dv-aibol-amantai-8254-app`: rolling update (maxUnavailable 0,
   readiness on `/readyz` which checks the DB), the new pods read the new file. Expected impact:
   a short period (seconds) where an old pod opening a new connection gets an error. To get
   **zero** errors, use a dual-user scheme (`app_rw_a` / `app_rw_b`: create the second, switch the
   app, then drop the first). That is not built here; it is the next step.
6. Verify: `/readyz` 200, `ops/healthcheck.sh`, the old password rejected (same check as step 2 above).
7. Record it: CloudTrail `GetSecretValue` events for the old version, a post-mortem.

## Consequences
- Rotation is manual and needs an approved Terraform plan (the lab cannot run the Secrets Manager
  rotation Lambda: no IAM role creation). Ideal outside the lab: Secrets Manager managed rotation
  plus External Secrets Operator with a refresh interval, and the app re-reading `*_FILE` on
  connect failure.
- The Terraform state holds the value (local state, git-ignored, ADR 0002); never printed.
