#!/usr/bin/env bash
# Runs ON THE k3s NODE (systemd timer dv-aibol-amantai-8254-ecr-refresh.timer, every 6 h and
# 2 min after boot). Refreshes the image pull Secret dv-aibol-amantai-8254-ecr: ECR tokens
# live 12 h, so a 6 h period always leaves a valid token, also right after a lab restart.
# AWS access: the node's instance profile (LabRole, ECR read). No keys anywhere.
# The token stays in a shell variable and reaches kubectl through a /dev/fd pipe:
# never in argv, a file, the journal or this script's output (only its length is logged).
set -euo pipefail
NS=dv-aibol-amantai-8254
NAME=dv-aibol-amantai-8254-ecr
REGION=us-east-1
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
k() { k3s kubectl -n "$NS" "$@"; }

k3s kubectl get ns "$NS" >/dev/null 2>&1 || { echo "namespace $NS missing, nothing to do"; exit 0; }
account=$(aws sts get-caller-identity --query Account --output text)
registry="$account.dkr.ecr.$REGION.amazonaws.com"
token=$(aws ecr get-login-password --region "$REGION")
[ -n "$token" ] || { echo "ERROR: empty ECR token" >&2; exit 1; }
auth=$(printf 'AWS:%s' "$token" | base64 -w0)

k create secret generic "$NAME" --type=kubernetes.io/dockerconfigjson \
  --from-file=.dockerconfigjson=<(printf '{"auths":{"%s":{"username":"AWS","password":"%s","auth":"%s"}}}' "$registry" "$token" "$auth") \
  --dry-run=client -o yaml \
  | k label --local -f - app.kubernetes.io/part-of=$NS managed-by=ecr-refresh-timer -o yaml \
  | k annotate --local -f - dv-aibol-amantai-8254/refreshed-at="$(date -u +%Y-%m-%dT%H:%M:%SZ)" -o yaml \
  | k apply -f - >/dev/null
echo "secret $NAME refreshed for $registry at $(date -u +%H:%M:%SZ) (token ***, ${#token} chars, valid 12 h)"
unset token auth
