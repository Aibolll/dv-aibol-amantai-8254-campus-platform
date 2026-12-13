#!/usr/bin/env bash
# CI password-policy gate for variant dv-aibol-amantai-8254:
#   minimum length 16, symbol NOT required (same as MySQL validate_password).
# Calls POST <base_url>/api/admin/check-password with weak and strong examples.
# Fails (exit 1) if any weak example is accepted or any strong example is rejected.
# The examples are fake, public test strings, never real credentials.
# Usage: ops/check_password_policy.sh [base_url]   (default http://127.0.0.1:8000)
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" || $# -gt 1 ]]; then
  echo "usage: $0 [base_url]" >&2
  exit 64
fi
base_url="${1:-http://127.0.0.1:8000}"

# must be REJECTED
weak=(
  "password"              # common, short
  "passwordpassword"      # 16 chars but common
  "CareerFair20261"       # 15 chars: one below the minimum
  "careerfairbooths2026"  # no upper case
  "CAREERFAIRBOOTHS2026"  # no lower case
  "CareerFairBoothsXyz"   # no digit
)
# must be ACCEPTED (>= 16 chars, upper + lower + digit, no symbol needed)
strong=(
  "CareerFairBooths2026"  # no symbol: must pass because symbol is not required
  "Booth42CompanyHall7A"
  "Dv8254BoothsCareerFairX"
)

check() {
  local pw="$1" body
  body=$(printf '{"password": "%s"}' "$pw")
  curl -fsS -X POST -H 'content-type: application/json' -d "$body" \
    "$base_url/api/admin/check-password" |
    python3 -c 'import json,sys; print(str(json.load(sys.stdin)["ok"]).lower())'
}

fail=0
for pw in "${weak[@]}"; do
  res=$(check "$pw")
  if [[ "$res" == "false" ]]; then
    echo "OK   weak   rejected (len ${#pw})"
  else
    echo "FAIL weak   ACCEPTED (len ${#pw}): policy too loose" >&2
    fail=1
  fi
done
for pw in "${strong[@]}"; do
  res=$(check "$pw")
  if [[ "$res" == "true" ]]; then
    echo "OK   strong accepted (len ${#pw})"
  else
    echo "FAIL strong REJECTED (len ${#pw}): policy too strict" >&2
    fail=1
  fi
done

if [[ $fail -ne 0 ]]; then
  echo "password policy gate FAILED (variant: min 16, symbol not required)" >&2
  exit 1
fi
echo "password policy gate passed (variant: min 16, symbol not required)"
