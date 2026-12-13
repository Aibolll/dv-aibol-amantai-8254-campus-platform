#!/usr/bin/env bash
# Apply Kubernetes manifests of dv-aibol-amantai-8254 to the k3s node through SSM
# (port 6443 is not open to the internet, so kubectl runs on the node).
# Renders locally: k8s/namespace.yaml + `kubectl kustomize <dir>` + ConfigMap
# dv-aibol-amantai-8254-mysql-sql generated from sql/*.mysql.sql (no secrets in any of them).
# The init Job is deleted first so it re-runs (Jobs are immutable).
#
# Usage: ops/k8s_apply.sh [--dry-run] <kustomize-dir | file.yaml>
#   --dry-run   creates NOTHING. --dry-run=server (API server checks schemas, Pod Security
#               "restricted", admission) if the namespace exists, else --dry-run=client
#               (a server dry run cannot place objects into a namespace that does not exist yet).
# Exit: non-zero if rendering or kubectl fails.
set -euo pipefail
usage() { echo "usage: $0 [--dry-run] <kustomize-dir|file.yaml>" >&2; exit 64; }
dry=""
[[ "${1:-}" == "--dry-run" ]] && { dry="yes"; shift; }
[[ $# -eq 1 && "$1" != "-h" && "$1" != "--help" ]] || usage
target="$1"
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
ns=dv-aibol-amantai-8254

rendered="$(mktemp)"; trap 'rm -f "$rendered"' EXIT
{
  cat "$root/k8s/namespace.yaml"
  if [[ -d "$target" ]]; then
    echo '---'; kubectl kustomize "$target"
    if [[ "$(basename "$target")" == "mysql" ]]; then
      echo '---'
      kubectl create configmap "$ns-mysql-sql" -n "$ns" --dry-run=client -o yaml \
        --from-file=roles.mysql.sql="$root/sql/roles.mysql.sql" \
        --from-file=schema.mysql.sql="$root/sql/schema.mysql.sql"
    fi
  elif [[ "$target" != *namespace.yaml ]]; then
    echo '---'; cat "$target"
  fi
} > "$rendered"
grep -qE '^kind: Secret$' "$rendered" && { echo "error: refusing to apply a Secret from git" >&2; exit 1; }

{
  echo "set -euo pipefail"
  echo "f=\$(mktemp); trap 'rm -f \$f' EXIT"
  echo "cat > \$f <<'DV_YAML_EOF'"; cat "$rendered"; echo "DV_YAML_EOF"
  if [[ -z "$dry" ]] && grep -q "name: $ns-mysql-init" "$rendered"; then
    echo "k3s kubectl -n $ns delete job $ns-mysql-init --ignore-not-found"
  fi
  if [[ -n "$dry" ]]; then
    echo "if k3s kubectl get ns $ns >/dev/null 2>&1; then m=server; else m=client; echo \"namespace $ns absent -> client dry run\"; fi"
    echo "k3s kubectl apply --dry-run=\$m -f \$f"
    echo "k3s kubectl get ns $ns >/dev/null 2>&1 && echo \"namespace $ns exists\" || echo \"namespace $ns still absent: nothing was created\""
  else
    echo "k3s kubectl apply -f \$f"
  fi
} | "$here/node_exec.sh"
