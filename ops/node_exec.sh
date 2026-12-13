#!/usr/bin/env bash
# Run shell commands on the dv-aibol-amantai-8254 k3s node through SSM Run Command
# (no SSH, no open port, no session-manager-plugin). Commands are read from stdin.
# Credentials: AWS env vars of the operator; the node itself uses its instance profile.
# Usage: echo 'k3s kubectl get nodes -o wide' | ops/node_exec.sh [instance-id]
#        ops/node_exec.sh < script.sh
# Exit code: the remote command's exit code (non-zero on failure / timeout).
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  echo "usage: <commands on stdin> | $0 [instance-id]" >&2
  exit 64
fi
region="${AWS_DEFAULT_REGION:-us-east-1}"
# AWS CLI on Windows prints with the console code page; remote output may contain UTF-8
export PYTHONUTF8=1 PYTHONIOENCODING=utf-8
iid="${1:-$(aws ec2 describe-instances --region "$region" \
  --filters Name=tag:Name,Values=dv-aibol-amantai-8254-k3s-server Name=instance-state-name,Values=running \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)}"
[[ "$iid" == i-* ]] || { echo "error: running node not found" >&2; exit 1; }

script="$(cat)"
[[ -n "$script" ]] || { echo "error: no commands on stdin" >&2; exit 64; }

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
# JSON-encode the script as ONE bash command (AWS-RunShellScript uses /bin/sh = dash);
# python is only used for safe quoting
python -c 'import json,shlex,sys; print(json.dumps({"commands":["bash -o pipefail -c " + shlex.quote(sys.stdin.read())],"executionTimeout":["600"]}))' \
  <<<"$script" > "$tmp"

cid=$(aws ssm send-command --region "$region" --instance-ids "$iid" \
  --document-name AWS-RunShellScript --comment "dv-aibol-amantai-8254 ops/node_exec.sh" \
  --parameters "file://$(cygpath -w "$tmp" 2>/dev/null || echo "$tmp")" \
  --query Command.CommandId --output text)

status=Pending
for _ in $(seq 1 120); do
  status=$(aws ssm get-command-invocation --region "$region" --command-id "$cid" --instance-id "$iid" \
    --query Status --output text 2>/dev/null || echo Pending)
  case "$status" in Pending|InProgress|Delayed) sleep 3 ;; *) break ;; esac
done

aws ssm get-command-invocation --region "$region" --command-id "$cid" --instance-id "$iid" \
  --query StandardOutputContent --output text
err=$(aws ssm get-command-invocation --region "$region" --command-id "$cid" --instance-id "$iid" \
  --query StandardErrorContent --output text)
[[ -n "$err" && "$err" != "None" ]] && echo "--- stderr:" && echo "$err"
code=$(aws ssm get-command-invocation --region "$region" --command-id "$cid" --instance-id "$iid" \
  --query ResponseCode --output text)
echo "[ssm status: $status, remote exit code: $code]"
[[ "$status" == "Success" ]]
