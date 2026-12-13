#!/usr/bin/env bash
# Run a k6 load scenario from the student laptop against the app's public URL
# (node public IP re-read every run: it changes after a lab restart).
#   hpa      ops/load/k6-hpa.js      10 -> 30 virtual users, ~7 min (HPA 60% demo)
#   rollout  ops/load/k6-rollout.js  constant RATE req/s for DURATION, fails on ANY error
# Usage: ops/load.sh hpa|rollout      env: DURATION=3m RATE=20 VERSIONS=0.1.0,0.1.1
# Exit:  k6 exit code (99 = a threshold failed, e.g. a failed request during a rollout).
set -euo pipefail
K6_IMAGE=grafana/k6:1.8.3
here="$(cd "$(dirname "$0")" && pwd)"
case "${1:-}" in
  hpa) script="$here/load/k6-hpa.js" ;;
  rollout) script="$here/load/k6-rollout.js" ;;
  *) echo "usage: $0 hpa|rollout" >&2; exit 64 ;;
esac
export PYTHONUTF8=1
ip="$(aws ec2 describe-instances --region "${AWS_DEFAULT_REGION:-us-east-1}" \
  --filters Name=tag:Name,Values=dv-aibol-amantai-8254-k3s-server Name=instance-state-name,Values=running \
  --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)"
[[ "$ip" =~ ^[0-9.]+$ ]] || { echo "error: node public IP not found" >&2; exit 1; }
echo "k6 $K6_IMAGE -> http://$ip ($1)"
docker run --rm -i -e BASE_URL="http://$ip" -e DURATION -e RATE -e VERSIONS \
  "$K6_IMAGE" run --quiet - < "$script"
