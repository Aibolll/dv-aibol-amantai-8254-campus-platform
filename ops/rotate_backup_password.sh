#!/usr/bin/env bash
# Finish the rotation of the MySQL `backup` password of dv-aibol-amantai-8254 INSIDE the cluster.
# Step 1 (by hand, approved plan first) puts a NEW value into Secrets Manager:
#   terraform -chdir=terraform apply \
#     -replace='random_password.secret["mysql-backup-password"]' \
#     -replace='aws_secretsmanager_secret_version.secret["mysql-backup-password"]'
# Step 2 (this script, one SSM session on the node, values never leave the node, never printed):
#   a) keep the OLD value from the K8s Secret in a shell variable; stop (exit 3) if Secrets Manager
#      still holds the same value (nothing rotated)
#   b) sync Secrets Manager -> K8s Secrets (same code as ops/sync_secrets.sh, lengths only)
#   c) re-run the init Job: ALTER USER backup with the new value (other accounts get their
#      unchanged values again; MySQL is not restarted, the PVC is not touched)
#   d) log in as `backup` from an app pod (label mysql-client) with the OLD value -> must be
#      rejected (MySQL 1045), with the NEW value -> must be accepted; only the result is printed
# Then: ops/backup.sh (dump with the new password) and ops/healthcheck.sh.
# Usage: ops/rotate_backup_password.sh      (no arguments)
# Exit:  0 rotated and verified, 1 a step failed, 3 nothing to rotate, 64 usage.
set -euo pipefail
if [[ $# -gt 0 ]]; then
  echo "usage: $0   # finish the backup-password rotation in the cluster (see header)" >&2
  exit 64
fi
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
job_yaml="$(kubectl kustomize "$root/k8s/mysql" | awk 'BEGIN{RS="\n---\n"} /\nkind: Job\n/ {print}')"
[[ -n "$job_yaml" ]] || { echo "error: init Job not found in k8s/mysql" >&2; exit 1; }
m=REMOTE   # heredoc marker used in ops/sync_secrets.sh
sync_body="$(sed -n "/<<'$m'\$/,/^$m\$/p" "$here/sync_secrets.sh" | sed '1d;$d')"

{
  cat <<'REMOTE'
set -euo pipefail
N=dv-aibol-amantai-8254; K="k3s kubectl -n $N"
sha() { printf '%s' "$1" | sha256sum | cut -c1-64; }
echo "## a) compare (hashes are compared on the node, nothing printed)"
old=$($K get secret "$N-mysql-backup" -o jsonpath='{.data.backup-password}' | base64 -d)
cur=$(aws secretsmanager get-secret-value --region us-east-1 --secret-id "$N/mysql-backup-password" --query SecretString --output text)
[ -n "$old" ] && [ -n "$cur" ] || { echo "ERROR: old or new value is empty" >&2; exit 1; }
if [ "$(sha "$old")" = "$(sha "$cur")" ]; then
  echo "nothing to rotate: Secrets Manager value equals the K8s Secret (run the terraform -replace step first)"
  exit 3
fi
unset cur
echo "Secrets Manager holds a NEW value for $N/mysql-backup-password (differs from the K8s Secret)"
echo; echo "## b) sync Secrets Manager -> K8s Secrets"
REMOTE
  # the sync code runs in a subshell so its `set`/variables do not leak; $old stays in this shell
  echo "("; printf '%s\n' "$sync_body"; echo ")"
  echo "echo; echo '## c) re-run the init Job (ALTER USER backup)'"
  echo "\$K delete job \$N-mysql-init --ignore-not-found --wait=true"
  echo "cat <<'DV_JOB_EOF' | \$K apply -f -"
  printf '%s\n' "$job_yaml"
  echo "DV_JOB_EOF"
  cat <<'REMOTE'
if ! $K wait --for=condition=complete "job/$N-mysql-init" --timeout=180s; then
  $K logs "job/$N-mysql-init" >&2 || true; exit 1
fi
$K logs "job/$N-mysql-init" | grep -E "policy ok: backup-password|roles applied|ERROR" || true
echo; echo "## d) log in as backup from an app pod (label mysql-client), result only"
try() {
  printf '%s' "$1" | $K exec -i "deploy/$N-app" -c app -- python -c '
import sys, pymysql
pw = sys.stdin.read()
try:
    c = pymysql.connect(host="dv-aibol-amantai-8254-mysql", user="backup", password=pw, database="career_fair", connect_timeout=5)
    c.cursor().execute("SELECT 1"); c.close(); print("accepted")
except pymysql.err.OperationalError as e:
    print(f"rejected (MySQL error {e.args[0]})")'
}
r_old=$(try "$old"); unset old
new=$($K get secret "$N-mysql-backup" -o jsonpath='{.data.backup-password}' | base64 -d)
r_new=$(try "$new"); unset new
echo "OLD backup password: $r_old"
echo "NEW backup password: $r_new"
echo; echo "## MySQL and app after the rotation"
$K get pod "$N-mysql-0" --no-headers | awk '{print "mysql-0 ready="$2, "restarts="$4, "age="$5}'
echo "statefulset revision: $($K get sts "$N-mysql" -o jsonpath='{.status.currentRevision}')"
$K get deploy "$N-app" --no-headers | awk '{print "app ready="$2}'
case "$r_old" in "rejected (MySQL error 1045)") ;; *) echo "RESULT: FAIL: old password not rejected" >&2; exit 1;; esac
[ "$r_new" = accepted ] || { echo "RESULT: FAIL: new password not accepted" >&2; exit 1; }
echo "RESULT: OK: backup password rotated; old value rejected, new value accepted"
REMOTE
} | "$here/node_exec.sh"
