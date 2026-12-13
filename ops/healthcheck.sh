#!/usr/bin/env bash
# One-shot health check of dv-aibol-amantai-8254 (run first when "the app is down").
# From the laptop: public URL /healthz and /readyz, age of the newest S3 backup.
# On the node (SSM): k3s service, node Ready, pods ready, MySQL ping, ECR pull secret age,
# refresh timer, data-volume usage. Prints one OK/FAIL line per check, never a secret.
# Usage: ops/healthcheck.sh       Exit: number of failed checks (0 = healthy), 64 usage.
set -euo pipefail
[[ $# -eq 0 ]] || { echo "usage: $0   # prints OK/FAIL per check, exit = failed count" >&2; exit 64; }
here="$(cd "$(dirname "$0")" && pwd)"
export PYTHONUTF8=1
region="${AWS_DEFAULT_REGION:-us-east-1}"
fails=0
ok()  { echo "OK    $*"; }
bad() { echo "FAIL  $*"; fails=$((fails + 1)); }

ip="$(aws ec2 describe-instances --region "$region" \
  --filters Name=tag:Name,Values=dv-aibol-amantai-8254-k3s-server Name=instance-state-name,Values=running \
  --query 'Reservations[0].Instances[0].PublicIpAddress' --output text 2>/dev/null || true)"
if [[ "$ip" =~ ^[0-9.]+$ ]]; then
  ok "node running, public IP $ip"
  for p in healthz readyz; do
    code="$(curl -s -o /dev/null -w '%{http_code}' -m 10 "http://$ip/$p" || true)"
    if [[ "$code" == 200 ]]; then ok "http://$ip/$p -> 200"; else bad "http://$ip/$p -> ${code:-no answer}"; fi
  done
else
  bad "no running node dv-aibol-amantai-8254-k3s-server"
fi

bucket=dv-aibol-amantai-8254-backups-633116844163
last="$(aws s3api list-objects-v2 --region "$region" --bucket "$bucket" --prefix mysql/career_fair/ \
  --query 'sort_by(Contents,&LastModified)[-1].LastModified' --output text 2>/dev/null || true)"
if [[ -n "$last" && "$last" != None ]]; then
  age_h=$(( ( $(date -u +%s) - $(date -u -d "$last" +%s) ) / 3600 ))
  if [[ $age_h -le 26 ]]; then ok "newest backup $age_h h old ($last)"; else bad "newest backup $age_h h old (> 26 h): run ops/backup.sh"; fi
else
  bad "no backup in s3://$bucket/mysql/career_fair/: run ops/backup.sh"
fi

if [[ "$ip" =~ ^[0-9.]+$ ]]; then
  remote="$("$here/node_exec.sh" <<'REMOTE' 2>&1 || true
N=dv-aibol-amantai-8254; K="k3s kubectl -n $N"
ok()  { echo "OK    $*"; }
bad() { echo "FAIL  $*"; }
systemctl is-active --quiet k3s && ok "k3s service active" || bad "k3s service not active (journalctl -u k3s)"
[ "$(k3s kubectl get node -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}')" = True ] && ok "node Ready" || bad "node not Ready"
notready=$($K get pods --no-headers | awk '$3!="Completed" && ($3!="Running" || split($2,a,"/") && a[1]!=a[2])' | wc -l)
[ "$notready" -eq 0 ] && ok "all pods in $N ready" || bad "$notready pod(s) not ready (kubectl get pods,events)"
$K exec "$N-mysql-0" -c mysql -- mysqladmin ping -h 127.0.0.1 --silent >/dev/null 2>&1 && ok "MySQL answers ping" || bad "MySQL does not answer"
at=$($K get secret "$N-ecr" -o go-template='{{index .metadata.annotations "dv-aibol-amantai-8254/refreshed-at"}}' 2>/dev/null || true)
if [ -n "$at" ]; then
  h=$(( ( $(date -u +%s) - $(date -u -d "$at" +%s) ) / 3600 ))
  [ "$h" -lt 12 ] && ok "ECR pull secret refreshed $h h ago" || bad "ECR pull secret $h h old: ops/ecr_refresh.sh run"
else
  bad "ECR pull secret missing: ops/ecr_refresh.sh run"
fi
systemctl is-active --quiet "$N-ecr-refresh.timer" && ok "ECR refresh timer active" || bad "ECR refresh timer not active"
use=$(df --output=pcent /mnt/k3s-data | tail -1 | tr -dc 0-9)
[ "$use" -lt 80 ] && ok "data volume /mnt/k3s-data $use% used" || bad "data volume /mnt/k3s-data $use% used"
REMOTE
)"
  echo "$remote" | grep -E '^(OK|FAIL) '
  fails=$((fails + $(echo "$remote" | grep -c '^FAIL ' || true)))
  echo "$remote" | grep -q '^\[ssm status: Success' || bad "SSM command to the node failed"
fi
echo "---"
echo "failed checks: $fails"
exit $(( fails > 125 ? 125 : fails ))
