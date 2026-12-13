#!/usr/bin/env bash
# Restore a MySQL backup of dv-aibol-amantai-8254 from S3.
#   --verify [latest|<s3 key>]     DEFAULT. Restore test on a TEMPORARY MySQL in the pod
#                                  dv-aibol-amantai-8254-restore-test: SHA-256 check, load, compare row
#                                  count / CHECKSUM TABLE with the backup and with production (read as
#                                  app_ro), delete all rows in the copy, restore again, rows are back.
#                                  Production is never written. The pod is deleted at the end.
#   --to-production <s3 key> --confirm-overwrite
#                                  Break-glass: load the dump into the PRODUCTION database career_fair
#                                  (as root over the local socket of the MySQL pod). Refuses without
#                                  the confirmation flag. Take a fresh ops/backup.sh first.
# Secrets: never printed; passwords stay in files mounted from Secrets and reach mysql via /dev/fd.
# Usage: ops/restore.sh [--verify [latest|KEY]] | --to-production KEY --confirm-overwrite
# Exit:  0 ok, 1 restore/compare failed, 2 refused (missing confirmation), 64 usage.
set -euo pipefail
usage() { sed -n '2,15p' "$0" >&2; exit 64; }
mode=verify; key=latest; confirm=no
case "${1:-}" in
  ""|--verify) [[ -n "${2:-}" ]] && key="$2" ;;
  --to-production) mode=production; key="${2:-}"; [[ "${3:-}" == "--confirm-overwrite" ]] && confirm=yes ;;
  -h|--help|*) usage ;;
esac
[[ "$key" =~ ^(latest|mysql/[A-Za-z0-9_./-]+\.sql\.gz)$ ]] || { echo "error: bad key '$key'" >&2; exit 64; }
if [[ "$mode" == production ]]; then
  [[ "$key" != latest ]] || { echo "error: --to-production needs an explicit S3 key" >&2; exit 64; }
  [[ "$confirm" == yes ]] || { echo "refused: production restore needs --confirm-overwrite" >&2; exit 2; }
fi
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"

{
  echo "set -euo pipefail"
  echo "N=dv-aibol-amantai-8254; K=\"k3s kubectl -n \$N\"; P=\$N-restore-test; MODE=$mode"
  echo "trap '\$K delete pod \$P --ignore-not-found --wait=false >/dev/null 2>&1' EXIT"
  echo "\$K delete pod \$P --ignore-not-found --wait=true >/dev/null"
  echo "cat <<'DV_YAML_EOF' | \$K apply -f - >/dev/null"
  sed "s|value: \"latest\"   # RESTORE_KEY.*|value: \"$key\"|" "$root/k8s/backup/restore-test-pod.yaml"
  echo "DV_YAML_EOF"
  cat <<'REMOTE'
if ! $K wait --for=condition=Ready "pod/$P" --timeout=300s >/dev/null; then
  echo "ERROR: restore-test pod not ready" >&2
  $K logs "$P" -c fetch >&2 || true
  $K describe pod "$P" | tail -20 >&2
  exit 1
fi
echo "--- fetch:"; $K logs "$P" -c fetch
if [ "$MODE" = production ]; then
  echo "--- loading into PRODUCTION career_fair (root, local socket of mysql-0)"
  $K exec "$P" -c mysql -- cat /restore/dump.sql.gz | gunzip | $K exec -i "$N-mysql-0" -c mysql -- bash -c \
    'mysql --defaults-extra-file=<(printf "[client]\nuser=root\nsocket=/var/run/mysqld/mysqld.sock\npassword=\"%s\"\n" "$(cat /run/secrets/mysql/root-password)") career_fair'
  echo "production restore done"
  exit 0
fi
$K exec -i "$P" -c mysql -- bash -s <<'INPOD'
set -euo pipefail
tmp() { printf '[client]\nuser=root\nsocket=/var/run/mysqld/mysqld.sock\npassword="%s"\n' "$(cat /run/temp-root/password)"; }
prd() { printf '[client]\nhost=dv-aibol-amantai-8254-mysql\nuser=app_ro\npassword="%s"\n' "$(cat /run/secrets/compare/app-ro-password)"; }
t()   { mysql --defaults-extra-file=<(tmp) --table career_fair_restore -e "$1"; }
tn()  { mysql --defaults-extra-file=<(tmp) -N career_fair_restore -e "$1"; }
p()   { mysql --defaults-extra-file=<(prd) --table career_fair -e "$1"; }
pn()  { mysql --defaults-extra-file=<(prd) -N career_fair -e "$1"; }
load() { gunzip -c /restore/dump.sql.gz | mysql --defaults-extra-file=<(tmp) career_fair_restore; }
fail() { echo "RESULT: FAIL: $*"; exit 1; }
# shellcheck disable=SC1091
. /restore/meta.env
echo "backup: $key  sha256: $sha256  booths rows recorded at backup time: $rows_booths"
echo; echo "## 1. load into the TEMPORARY database career_fair_restore (temporary MySQL in this pod)"
load
t "SELECT COUNT(*) AS rows_restored, MAX(id) AS max_id FROM booths; CHECKSUM TABLE booths;"
n1=$(tn "SELECT COUNT(*) FROM booths"); c1=$(tn "CHECKSUM TABLE booths" | awk '{print $2}')
[ "$n1" = "$rows_booths" ] || fail "restored $n1 rows, backup recorded $rows_booths"
echo; echo "## production career_fair, read-only as app_ro (not modified)"
p "SELECT CURRENT_USER() AS reader, COUNT(*) AS rows_production, MAX(id) AS max_id FROM booths; CHECKSUM TABLE booths;"
cp=$(pn "CHECKSUM TABLE booths" | awk '{print $2}')
[ "$cp" = "$c1" ] && echo "checksum copy == production: data identical" || echo "checksum copy != production: production changed after the backup (expected if data was written since)"
echo; echo "## 2. simulate data loss in the TEMPORARY copy"
t "DELETE FROM booths; SELECT COUNT(*) AS rows_after_delete FROM booths;"
echo; echo "## 3. restore again from the same backup"
load
t "SELECT COUNT(*) AS rows_after_restore FROM booths; SELECT id, company, booth_number FROM booths ORDER BY id;"
n2=$(tn "SELECT COUNT(*) FROM booths"); c2=$(tn "CHECKSUM TABLE booths" | awk '{print $2}')
[ "$n2" = "$rows_booths" ] || fail "after re-restore $n2 rows, expected $rows_booths"
[ "$c2" = "$c1" ] || fail "checksum after re-restore differs"
echo; echo "RESULT: OK: backup restored, $n2 rows back after the simulated loss, checksum $c2 identical"
INPOD
REMOTE
} | "$here/node_exec.sh"
