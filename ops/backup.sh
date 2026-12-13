#!/usr/bin/env bash
# Run the MySQL backup of dv-aibol-amantai-8254 NOW: creates a Job from the CronJob
# dv-aibol-amantai-8254-mysql-backup (schedule 53 4 * * * UTC), waits for it and prints the S3 key,
# size and SHA-256 from the job log. Use it when the lab node was stopped at 04:53 UTC, before a demo,
# or before any risky change. No password or key is printed (the dump runs as `backup`).
# Usage: ops/backup.sh            (no arguments)
# Exit:  0 backup uploaded, 1 job failed / timed out (the job's events and logs are printed).
set -euo pipefail
if [[ $# -gt 0 ]]; then
  echo "usage: $0   # run the MySQL backup CronJob once and wait (max 5 min)" >&2
  exit 64
fi
here="$(cd "$(dirname "$0")" && pwd)"
"$here/node_exec.sh" <<'REMOTE'
set -euo pipefail
N=dv-aibol-amantai-8254; K="k3s kubectl -n $N"
job="$N-mysql-backup-manual-$(date -u +%Y%m%d%H%M%S)"
$K create job --from="cronjob/$N-mysql-backup" "$job"
for _ in $(seq 1 100); do
  ok=$($K get job "$job" -o jsonpath='{.status.succeeded}'); bad=$($K get job "$job" -o jsonpath='{.status.failed}')
  [ "${ok:-0}" -ge 1 ] && break
  if [ "${bad:-0}" -ge 3 ]; then break; fi
  sleep 3
done
echo "--- dump:";   $K logs "job/$job" -c dump   || true
echo "--- upload:"; $K logs "job/$job" -c upload || true
if [ "$($K get job "$job" -o jsonpath='{.status.succeeded}')" != "1" ]; then
  echo "ERROR: backup job $job did not succeed" >&2
  $K describe job "$job" | tail -15 >&2
  exit 1
fi
echo "backup job $job: Complete"
REMOTE
