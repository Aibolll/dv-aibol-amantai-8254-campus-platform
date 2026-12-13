#!/usr/bin/env bash
# Save command output as report evidence in docs/evidence/ (one flat folder).
#   Line 1: the command, line 2: date/time UTC, then the output (stdout+stderr).
# Usage: ops/evidence.sh NN-<section>-<description> '<command>'
# Example: ops/evidence.sh 12-db-app_ro-insert-denied 'kubectl exec ... '
# Masks values of any env var named *PASSWORD*, *SECRET*, *TOKEN*, *KEY* as ***.
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 NN-<section>-<description> '<command>'" >&2
  exit 64
fi

name="$1"
cmd="$2"
if [[ ! "$name" =~ ^[0-9]{2}-[a-z]+-[A-Za-z0-9._-]+$ ]]; then
  echo "error: name must look like 12-db-app_ro-insert-denied" >&2
  exit 65
fi

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/docs/evidence/$name.txt"
mkdir -p "$root/docs/evidence"

# Collect secret values from the environment to mask them in the output.
mask_args=()
while IFS='=' read -r key value; do
  if [[ "$key" =~ (PASSWORD|SECRET|TOKEN|KEY) && ${#value} -ge 4 ]]; then
    esc=$(printf '%s' "$value" | sed 's/[][\.*^$/|&]/\\&/g')
    mask_args+=(-e "s|$esc|***|g")
  fi
done < <(env)

set +e
output=$(bash -c "$cmd" 2>&1)
rc=$?
set -e

{
  echo "\$ $cmd"
  date -u '+%Y-%m-%d %H:%M:%S UTC'
  if [[ ${#mask_args[@]} -gt 0 ]]; then
    printf '%s\n' "$output" | sed "${mask_args[@]}"
  else
    printf '%s\n' "$output"
  fi
  echo "[exit code: $rc]"
} > "$out"

echo "saved $out (exit $rc)"
