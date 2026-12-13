#!/usr/bin/env bash
# Sync AWS Secrets Manager -> Kubernetes Secrets for dv-aibol-amantai-8254.
# Runs ON THE NODE through ops/node_exec.sh (SSM). The node reads Secrets Manager with its
# instance profile (LabRole); values never touch this laptop, git, SSM command text or logs.
# Inside the node values stay in shell variables and reach kubectl through /dev/fd pipes
# (not argv, not files). Output: secret and key names with value LENGTHS only.
#
# Creates:
#   dv-aibol-amantai-8254-mysql         root-password, admin-password, app-rw-password, app-ro-password,
#                                       backup-password   (init Job only; the MySQL pod mounts root-password only)
#   dv-aibol-amantai-8254-mysql-backup  backup-password   (backup CronJob: nothing else)
#   dv-aibol-amantai-8254-app-secrets   db-password (= app_rw), secret-key
#   dv-aibol-amantai-8254-grafana       admin-password (namespace dv-aibol-amantai-8254-monitoring, if it exists)
#
# Usage: ops/sync_secrets.sh [instance-id]    (namespace must exist: ops/k8s_apply.sh k8s/namespace.yaml)
# Exit:  non-zero if a secret is missing/empty or kubectl fails.
set -euo pipefail
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  echo "usage: $0 [instance-id]   # sync Secrets Manager -> K8s Secrets on the node" >&2
  exit 64
fi
here="$(cd "$(dirname "$0")" && pwd)"

"$here/node_exec.sh" "$@" <<'REMOTE'
set -euo pipefail
NS=dv-aibol-amantai-8254
P=dv-aibol-amantai-8254
k() { k3s kubectl -n "$NS" "$@"; }
get() {
  local v
  v=$(aws secretsmanager get-secret-value --region us-east-1 --secret-id "$P/$1" \
        --query SecretString --output text) || { echo "ERROR: cannot read $P/$1" >&2; exit 1; }
  [ -n "$v" ] || { echo "ERROR: $P/$1 is empty" >&2; exit 1; }
  printf '%s' "$v"
}
k3s kubectl get ns "$NS" >/dev/null || { echo "ERROR: namespace $NS missing" >&2; exit 1; }

root=$(get mysql-root-password); admin=$(get mysql-admin-password)
rw=$(get mysql-app-rw-password); ro=$(get mysql-app-ro-password); key=$(get app-secret-key)
bk=$(get mysql-backup-password)

# printf is a bash builtin: the value is not visible in the process list.
k create secret generic "$P-mysql" \
  --from-file=root-password=<(printf '%s' "$root") \
  --from-file=admin-password=<(printf '%s' "$admin") \
  --from-file=app-rw-password=<(printf '%s' "$rw") \
  --from-file=app-ro-password=<(printf '%s' "$ro") \
  --from-file=backup-password=<(printf '%s' "$bk") \
  --dry-run=client -o yaml | k label --local -f - app.kubernetes.io/part-of=$P managed-by=ops-sync-secrets -o yaml \
  | k apply -f -
k create secret generic "$P-app-secrets" \
  --from-file=db-password=<(printf '%s' "$rw") \
  --from-file=secret-key=<(printf '%s' "$key") \
  --dry-run=client -o yaml | k label --local -f - app.kubernetes.io/part-of=$P managed-by=ops-sync-secrets -o yaml \
  | k apply -f -
k create secret generic "$P-mysql-backup" \
  --from-file=backup-password=<(printf '%s' "$bk") \
  --dry-run=client -o yaml | k label --local -f - app.kubernetes.io/part-of=$P managed-by=ops-sync-secrets -o yaml \
  | k apply -f -
if k3s kubectl get ns "$NS-monitoring" >/dev/null 2>&1; then
  gp=$(get grafana-admin-password)
  k3s kubectl -n "$NS-monitoring" create secret generic "$P-grafana" \
    --from-file=admin-password=<(printf '%s' "$gp") \
    --dry-run=client -o yaml | k3s kubectl label --local -f - app.kubernetes.io/part-of=$P managed-by=ops-sync-secrets -o yaml \
    | k3s kubectl apply -f -
  unset gp
fi
unset root admin rw ro key bk

echo "--- synced (value lengths only, values never printed) ---"
for s in "$P-mysql" "$P-mysql-backup" "$P-app-secrets"; do
  k get secret "$s" -o go-template='{{.metadata.name}}:{{range $k, $v := .data}} {{$k}}=***({{len (base64decode $v)}} chars){{end}}{{"\n"}}'
done
k3s kubectl -n "$NS-monitoring" get secret "$P-grafana" -o go-template='{{.metadata.name}} (monitoring):{{range $k, $v := .data}} {{$k}}=***({{len (base64decode $v)}} chars){{end}}{{"\n"}}' 2>/dev/null || true
REMOTE
