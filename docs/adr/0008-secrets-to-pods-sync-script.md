# ADR 0008: How secrets reach pods (sync script on the node, files in pods)

- Status: accepted
- Date: 2026-12-14
- Variant: dv-aibol-amantai-8254 (AWS Secrets Manager, k3s single node, Learner Lab)

## Context
- **Source of truth:** all secret values (MySQL root/admin/app_rw/app_ro/backup, app SECRET_KEY, Grafana admin)
  live in AWS Secrets Manager under `dv-aibol-amantai-8254/*`. Terraform creates them with `random_password`.
- **Hard rules:**
  - pods must get the values without anyone copying them by hand;
  - no cloud keys on the node or in pods;
  - nothing secret in git, images, ConfigMaps or logs.
- **Learner Lab limits:** no IAM changes, so no IRSA / Pod Identity and no dedicated role for a controller.
  Only the node instance profile `LabInstanceProfile` (LabRole) exists.

## Decision
`ops/sync_secrets.sh`, run from the laptop, executes ON THE NODE through SSM Run Command.
1. The node reads Secrets Manager with its instance profile (IMDSv2). The laptop never sees a value, and
   the SSM command text holds no value.
2. Values stay in shell variables. `kubectl create secret --from-file=<(printf …)` passes them through
   `/dev/fd` pipes, never argv or files. The script prints only key names and lengths.
3. **Kubernetes Secrets:**
   - `dv-aibol-amantai-8254-mysql`: the MySQL passwords;
   - `dv-aibol-amantai-8254-mysql-backup`: the backup password only;
   - `dv-aibol-amantai-8254-app-secrets`: `db-password` and `secret-key`;
   - `dv-aibol-amantai-8254-grafana`: the Grafana admin password, in the monitoring namespace.
4. **Pods** mount only the keys they need (`items:`), as files with mode 0440:
   - the app reads `DB_PASSWORD_FILE` and `SECRET_KEY_FILE`;
   - MySQL reads `MYSQL_ROOT_PASSWORD_FILE`;
   - Grafana reads `GF_SECURITY_ADMIN_PASSWORD__FILE`;
   - mysqld-exporter gets only `app-ro-password`, through `secretKeyRef`.
5. **Rotation:** a new value in Secrets Manager → sync → `ALTER USER` through the init Job → consumers
   (ADR 0005).

## Why not External Secrets Operator
- ESO needs AWS credentials for its controller pod. Without IRSA it would run with the node role, which
  any pod on the node can also use. That is not better than the script, and it adds another controller,
  CRDs and images to scan (memory on a 4 GiB node).
- The sync is on demand, not continuous. That fits a lab where secrets change only by an approved
  rotation, and every run is visible as an SSM command in CloudTrail.

## Consequences
- **Drift:** a value changed in Secrets Manager reaches pods only after the next sync. The rotation
  runbook (ADR 0005) includes the sync step.
- **Etcd encryption:** Kubernetes Secrets are base64 in etcd on the node. k3s `--secrets-encryption` would
  encrypt them at rest. It is not enabled; this is noted as the next hardening step.
- **Production:** ESO or the Secrets Store CSI driver with a per-namespace IAM role (IRSA / EKS Pod
  Identity), with the least-privilege policy in REPORT section 8.
