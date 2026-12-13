# Rollback runbook: dv-aibol-amantai-8254-app

When a release is bad (errors, `/readyz` 503, alert `AppHigh5xxRate` / `AppHighP95Latency` firing), pick the
first path that fits. All paths keep 2 replicas serving: the rollout uses maxUnavailable 0, readiness on
`/readyz` and a 5 s preStop. AWS Learner Lab credentials must be set in env vars for `ops/` scripts.

| # | Path | Command | Time | When |
|---|---|---|---|---|
| 1 | Undo the last rollout | `ops/deploy.sh --rollback` (= `kubectl -n dv-aibol-amantai-8254 rollout undo deploy/dv-aibol-amantai-8254-app`) | ≈ 13 s, 0 failed requests of 7200 under load (evidence 32) | the previous ReplicaSet is the good one |
| 2 | Redeploy a known-good version | `ops/deploy.sh 0.1.0` (any tag already in ECR; tags are IMMUTABLE so the bits are the same) | ≈ 30 s | you need a specific older version, or several bad rollouts happened |
| 3 | Fix forward | `git revert <bad commit>` → PR → CI 6/6 → merge → tag `vX.Y.(Z+1)` → approve `production` → `ops/deploy.sh X.Y.(Z+1)` | 10–20 min | the bad change must be removed from main too |

## Steps (paths 1 and 2)
1. Confirm the problem with `ops/healthcheck.sh`, Prometheus `/alerts` and
   `kubectl -n dv-aibol-amantai-8254 logs deploy/dv-aibol-amantai-8254-app --tail=50`.
2. See what is running and what came before:
   `kubectl -n dv-aibol-amantai-8254 rollout history deploy/dv-aibol-amantai-8254-app`
   (the change-cause shows image version and release).
3. Roll back with path 1, or with path 2 for a specific version.
4. Verify:
   - `rollout status` reports success;
   - `curl http://<public IP>/info` shows the old version;
   - `/readyz` returns 200;
   - the alerts resolve within 5 minutes.
5. Record what happened: the release, the time and the reason, in the GitHub Release notes or an issue.

## Database
- Schema changes must be backward compatible (expand → migrate → contract), so the previous version still
  runs on the new schema. This is the case for all releases so far: the schema is created by the init Job,
  and the app only does DML.
- If data was damaged, test first with `ops/restore.sh --verify latest`. Then, as break-glass,
  `ops/restore.sh --to-production <key> --confirm-overwrite`. Take a fresh `ops/backup.sh` before that.

## What is NOT a rollback
- Re-tagging an image in ECR: tags are immutable, a new version always gets a new tag.
- Deleting a GitHub Release or a git tag: the history stays; fix forward with a new patch version.
