# Career Fair Booths — dv-aibol-amantai-8254

CSS4003 DevOps 2 final project "My Service in Production" (Narxoz University).
Student: **Aibol Amantai**, variant prefix **`dv-aibol-amantai-8254`**.

A small web service that keeps the list of **companies and their booths at a
career fair** (company, booth number, description, an attached brochure). The
service itself is small on purpose: the project is everything around it —
Terraform on AWS, k3s, self-hosted MySQL, secrets from AWS Secrets Manager,
CI/CD with security gates, Prometheus/Grafana monitoring and Loki/Alloy logging.

> Built from the course template
> [weeebdev-edu/css4003-final-project](https://github.com/weeebdev-edu/css4003-final-project).

## My variant

| Field | Value |
|---|---|
| theme | Career fair booths |
| resource_prefix | `dv-aibol-amantai-8254` |
| vpc_cidr | `10.148.0.0/16` |
| db_engine | MySQL (self-hosted, StatefulSet + PVC) |
| clickhouse_required | no |
| cluster | k3s, 1 node |
| logging_stack | Loki + Alloy |
| password policy | min length 16, symbol not required |
| hpa_cpu_target | 60 % |
| alerts | 5xx ratio > 5 %, p95 latency > 600 ms |
| backup | cron `53 4 * * *` (UTC), S3 retention 30 days |

## Run it locally

You need Docker with Compose.

```bash
cp .env.example .env            # edit the values; never commit .env
docker compose up --build -d    # app + MySQL 8.4
curl localhost:8000/healthz     # {"status":"ok"}
curl localhost:8000/readyz      # {"ready":true,"checks":{"db":true,"storage":true}}
curl -X POST localhost:8000/api/booths -H 'content-type: application/json' \
     -d '{"company":"Kaspi.kz","booth_number":"A-12","description":"Backend internships"}'
curl localhost:8000/api/booths
# Prometheus (:9090) + Grafana (:3000) with a ready dashboard
docker compose --profile monitoring up --build -d
```

Tests and linter without Docker: `make venv && make test && make lint`.

## Endpoints

| Method & path | What it does |
|---|---|
| `GET /` | HTML page with app name, owner, version and the host that served it |
| `GET /info` | JSON: version, git sha, hostname, db engine, storage backend |
| `GET /healthz` | Liveness: the process is up (no dependencies checked) |
| `GET /readyz` | Readiness: database and storage reachable, else **503** |
| `GET /metrics` | Prometheus: `http_requests_total`, `http_request_duration_seconds`, `booths_total`, `db_up` |
| `GET/POST /api/booths` | List (with `limit`, `offset`) / create booths |
| `GET/PUT/DELETE /api/booths/{id}` | Read / update / delete one booth |
| `POST/GET /api/booths/{id}/attachment` | Upload / download a company brochure (multipart field `file`, max 10 MB) |
| `POST /api/admin/check-password` | `{"password": "..."}` → which password-policy rules pass |

Interactive API docs: `http://localhost:8000/docs`.

## Configuration (environment variables)

Every setting is an environment variable. **Any secret can instead be read from
a file**: `NAME_FILE=/path/to/file` (how Kubernetes Secrets are mounted).

| Variable | Required | Example / default | Meaning |
|---|---|---|---|
| `SECRET_KEY` | **yes** | 48 random chars | App secret, at least 32 characters. |
| `DB_URL` | **yes** | `mysql+pymysql://app_rw:${DB_PASSWORD}@mysql:3306/career_fair` | Database. |
| `DB_PASSWORD` | if `DB_URL` has `${DB_PASSWORD}` | from AWS Secrets Manager | Filled into `DB_URL`, URL-encoded. |
| `STORAGE_BACKEND` | no | `local` · `s3` | Where brochures go. |
| `BUCKET` | for s3 | `dv-aibol-amantai-8254-...` | Bucket name (or a folder for `local`). |
| `APP_NAME` | no | `Career Fair Booths` | Shown on the home page. |
| `APP_OWNER` | no | `Aibol Amantai (dv-aibol-amantai-8254)` | Shown on `/` and `/info`. |
| `APP_VERSION`, `GIT_SHA` | no | set by CI | Shown on `/info`. |
| `LOG_LEVEL`, `LOG_FORMAT` | no | `INFO`, `json` | Logging. |
| `PASSWORD_MIN_LENGTH` | no | `16` | Used by the password checker. |

Cloud credentials are **never** configured here: on AWS the app uses the EC2
instance profile (`LabInstanceProfile`) through boto3's default chain.

## Troubleshooting (app is down)

Start with the one-shot check (from the laptop, AWS env vars set): it prints OK/FAIL per check and exits with the number of failures.

```bash
ops/healthcheck.sh
```

| Symptom | Commands (`ops/node_exec.sh` runs them on the node through SSM) | What to look for |
|---|---|---|
| URL does not answer | `aws ec2 describe-instances ...` (new public IP after every lab restart), `curl -i http://<ip>/healthz` | instance stopped, wrong IP |
| k3s down | `systemctl status k3s`, `journalctl -u k3s -n 100 --no-pager`, `ss -ltnp` | 80/443 (Traefik) listening, 6443 local only, **no 3306** on the host |
| pods not ready | `k3s kubectl -n dv-aibol-amantai-8254 get pods,events --sort-by=.lastTimestamp`, `describe pod <pod>`, `logs <pod> --previous` | probe failures, OOMKilled, CrashLoopBackOff |
| `ImagePullBackOff` | `ops/ecr_refresh.sh run`, then `ops/ecr_refresh.sh status` | ECR token older than 12 h |
| `/readyz` 503 | `curl -s http://<ip>/readyz` | `checks.db` false = MySQL, `checks.storage` false = S3 / instance role |
| MySQL | `k3s kubectl -n dv-aibol-amantai-8254 logs dv-aibol-amantai-8254-mysql-0`, `exec ... -- mysqladmin ping -h 127.0.0.1` | crash recovery, disk full (`df -h /mnt/k3s-data`) |
| backup missing | `k3s kubectl -n dv-aibol-amantai-8254 get cronjob,jobs`, `logs job/<job> -c dump`, `-c upload`; `aws s3 ls s3://dv-aibol-amantai-8254-backups-633116844163/mysql/career_fair/ --recursive` | node stopped at 04:53 UTC → `ops/backup.sh` |
| data lost | `ops/restore.sh --verify latest` (test on a temporary copy), then `ops/restore.sh --to-production <key> --confirm-overwrite` | take `ops/backup.sh` first |
| bad release | `k3s kubectl -n dv-aibol-amantai-8254 rollout undo deploy/dv-aibol-amantai-8254-app` | `rollout history`, `/info` version |

## Release and rollback

- **Every merge to main:** workflow `cd` builds the verified commit, scans it (Trivy gate), and stores the image tar + SBOM + checksums as an artifact with a signed provenance attestation. It does not push or deploy (ADR 0007).
- **A release:** update `CHANGELOG.md`, then `git tag vX.Y.Z && git push origin vX.Y.Z`. Workflow `release` creates the GitHub Release and stops at the `production` environment until the reviewer approves. Then run `ops/deploy.sh X.Y.Z` with the lab credentials in env vars.
- **Rollback:** `ops/deploy.sh --rollback` (≈ 13 s) or `ops/deploy.sh <previous version>`; see [docs/rollback.md](docs/rollback.md).

## Repository layout

```
app/                 the service (FastAPI, SQLAlchemy, prometheus-client)
tests/               pytest suite (SQLite, no services needed)
Dockerfile           multi-stage, non-root, with HEALTHCHECK
compose.yaml         LOCAL development only (app + MySQL, optional monitoring)
deploy/local/        Prometheus + Grafana config for local monitoring
docs/evidence/       proof for the report (command outputs, screenshots)
```

Architecture, deploy-from-zero, rollback, troubleshooting, ADRs and the demo
video link are added as the project progresses (see `REPORT.md`).
