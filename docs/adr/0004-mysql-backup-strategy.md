# ADR 0004: MySQL backup strategy (logical dump to S3, daily 04:53 UTC, 30-day retention)

- Status: accepted
- Date: 2026-12-14
- Variant: dv-aibol-amantai-8254 (db_engine mysql, backup_cron_utc `53 4 * * *`, backup_retention_days 30)

## Context
MySQL 8.4 runs self-hosted as a StatefulSet on a single k3s node (ADR 0001). Its PVC lives on one EBS
volume: a node, volume or operator error can lose all data. The variant requires a daily backup at
**04:53 UTC** kept for **30 days**, and a tested restore. The data set is small (one schema, KB to MB).
Learner Lab limits: no IAM changes (LabRole via instance profile), nodes are stopped outside sessions.

## Decision
- **What:** logical backup with `mysqldump --single-transaction --no-tablespaces --set-gtid-purged=OFF
  --hex-blob` of `career_fair`, compressed with `gzip -6`. A consistent InnoDB snapshot without locking
  the app. Portable across 8.4.x patch versions and easy to restore into any database name.
- **Who dumps:** dedicated account `backup`@`10.42.%` with `SELECT, SHOW VIEW, TRIGGER` on
  `career_fair.*` only (no write, no PROCESS/RELOAD/LOCK TABLES). Password in Secrets Manager
  `dv-aibol-amantai-8254/mysql-backup-password`, synced into its own Secret
  `dv-aibol-amantai-8254-mysql-backup`, passed to mysqldump through `/dev/fd`.
- **When:** CronJob `dv-aibol-amantai-8254-mysql-backup`, `schedule: "53 4 * * *"`, `timeZone: Etc/UTC`,
  `concurrencyPolicy: Forbid`, `startingDeadlineSeconds: 3600`; on demand with `ops/backup.sh`.
- **Where:** `s3://dv-aibol-amantai-8254-backups-633116844163/mysql/career_fair/YYYY/MM/DD/
  dv-aibol-amantai-8254-career_fair-YYYYMMDDTHHMMSSZ.sql.gz`; SSE-S3, versioning, public access
  blocked, TLS-only policy, **lifecycle: current and noncurrent versions expire after 30 days**
  (Terraform, evidence 39). S3 stores a SHA-256 checksum; the hex digest, row count and server version
  are object metadata. Upload with boto3 and the node role through IMDSv2 (no keys).
- **Images:** init container `mysql:8.4.13.1` (mysqldump), main container our app image (boto3).

## Image choice (Trivy 0.77.0, HIGH/CRITICAL with a fix, 2026-12-13)
| Image | Size | HIGH/CRITICAL |
|---|---|---|
| `mysql:8.4.6` (current server) | 237 MB | 183 OS packages + 1 Python package of MySQL Shell |
| `mysql:8.4.13.1` (latest 8.4 LTS patch) | 231 MB | 28 OS packages + 1 Python package of MySQL Shell |
| `dv-aibol-amantai-8254-app:0.1.0` | 99 MB | 0 |
| `amazon/aws-cli:2.43.7` (not used) | 147 MB | 14 |

`mysqldump` exists only in MySQL images, so a MySQL image cannot be avoided (unlike the ECR refresh in
ADR 0003). We take the newest patch (28 instead of 183) and do not add aws-cli (our image uploads).
**Accepted risk:** the 28 findings in `mysql:8.4.13.1`: the container runs a few seconds a day as uid
999, read-only root FS, no capabilities, no listening port, only the backup password mounted.
Follow-up: upgrade the MySQL **server** 8.4.6 → 8.4.13.1 (same LTS line, in place, PVC kept), planned
separately after the first successful backup.

## Restore and test
`ops/restore.sh --verify latest` loads the newest dump into a **temporary** MySQL in the pod
`dv-aibol-amantai-8254-restore-test` (emptyDir data, random root password created in the pod, no Service,
NetworkPolicy without ingress), checks the SHA-256, compares the row count with the backup metadata and
`CHECKSUM TABLE` with production (read as `app_ro`), deletes all rows in the copy and restores again.
Production is never written by the test. `ops/restore.sh --to-production KEY --confirm-overwrite` is the
break-glass path (refuses without the flag).

## Consequences
- RPO up to 24 h (daily); RTO minutes (one small dump). Point-in-time recovery (binlog shipping) is out
  of scope for the lab and noted as the next step.
- Lab nodes are often stopped at 04:53 UTC: then no scheduled run happens; `ops/healthcheck.sh` flags a
  backup older than 26 h and `ops/backup.sh` runs it by hand.
- Ideal outside the lab: a least-privilege role allowing only `s3:PutObject` / `s3:GetObject` /
  `s3:ListBucket` on `mysql/*` of this bucket, and S3 Object Lock against deletion.
