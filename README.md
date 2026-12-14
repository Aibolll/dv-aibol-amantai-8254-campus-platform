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

Career Fair Booths is a small REST API for a career fair: booths (company, booth number, description, attachments in S3). It runs "in production" on a single-node k3s cluster in AWS (Learner Lab), with self-hosted MySQL, backups, secrets from AWS Secrets Manager, monitoring, CI security gates and a release pipeline with an approval gate. Course project CSS4003 DevOps 2, variant `dv-aibol-amantai-8254`.

## Architecture
Public part: orange; private part: green. Only 80/443 are open from the internet. MySQL, Prometheus and Grafana are ClusterIP only.

```mermaid
flowchart LR
  user([Internet user]) -->|HTTP 80/443 only| sg
  dev([Student laptop<br/>lab keys in env]) -->|SSM Run Command / port forwarding| node
  gh[GitHub Actions<br/>ci → cd → release<br/>Environment production] -.->|release assets + approval| dev
  dev -->|ops/deploy.sh: push image| ecr[(ECR<br/>dv-aibol-amantai-8254-app<br/>immutable tags)]
  subgraph aws[AWS us-east-1 · VPC 10.148.0.0/16]
    subgraph pub[PUBLIC subnet 10.148.1.0/24]
      sg{{SG: 80/443 from 0.0.0.0/0<br/>no 22, 3306, 6443}}
      sg --> node
      subgraph node[EC2 t3.medium · k3s single node · LabInstanceProfile]
        traefik[Traefik ingress<br/>/metrics → 403]
        subgraph ns[ns dv-aibol-amantai-8254 · PSA restricted]
          app[app Deployment ×2<br/>HPA 60 % CPU]
          db[(MySQL 8.4 StatefulSet<br/>PVC · ClusterIP only)]
          bk[CronJob backup<br/>53 4 * * * UTC]
          mx[mysqld-exporter]
        end
        subgraph mon[ns …-monitoring · PSA restricted · ClusterIP only]
          prom[Prometheus<br/>4 alert rules] --- graf[Grafana]
        end
        nex[node-exporter<br/>ns …-node-exporter]
        subgraph lg[ns …-logging · PSA restricted · ClusterIP only]
          alloy[Alloy DaemonSet<br/>pod logs via K8s API] --> loki[(Loki<br/>7-day retention · PVC)]
        end
        graf -.->|LogQL| loki
        traefik --> app --> db
        bk --> db
        mx --> db
        prom -.->|scrape| app & mx & nex
      end
    end
    subgraph priv[PRIVATE subnet 10.148.2.0/24]
      empty[no instances, no NAT<br/>ADR 0001]
    end
  end
  node -->|instance role, IMDSv2| sm[(Secrets Manager<br/>dv-aibol-amantai-8254/*)]
  bk -->|gzip + SHA-256| s3[(S3 backups<br/>versioned · SSE · 30-day lifecycle)]
  node -->|pull with 12 h token| ecr
  classDef public fill:#ffe9d6,stroke:#d9822b
  classDef private fill:#e3f2e3,stroke:#3c8c3c
  class pub public
  class priv private
```

Request path: client → SG 80 → Traefik → Service `dv-aibol-amantai-8254-app` → one of 2 app pods → MySQL (ClusterIP, NetworkPolicy admits only pods labelled `mysql-client`). Each request gets an `X-Request-ID` that appears in the app log line.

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

## Deploy from zero (AWS Learner Lab)
Prerequisite: the lab keys are set as environment variables (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`). Never put them into a file.

1. `terraform -chdir=terraform init && terraform -chdir=terraform plan -out=tfplan`, review the plan, then `terraform -chdir=terraform apply tfplan` and delete `tfplan`. This creates the VPC, SG, the EC2 node with k3s (user data), ECR, the S3 bucket and the secrets.
2. `ops/node_exec.sh <<< 'k3s kubectl get nodes -o wide'`: the node is Ready.
3. `ops/ecr_refresh.sh install`: a systemd timer refreshes the ECR pull secret every 6 h.
4. `ops/k8s_apply.sh k8s/namespace.yaml`, then `ops/sync_secrets.sh`: Secrets Manager → Kubernetes Secrets (only lengths are printed).
5. `ops/k8s_apply.sh` with `k8s/mysql`, then `k8s/app`, `k8s/backup`, `k8s/monitoring`. For `k8s/logging`, first apply `k8s/logging/namespace.yaml` with `kubectl apply` on the node (`k8s_apply.sh` only adds the app namespace), then `ops/k8s_apply.sh k8s/logging`.
6. `ops/healthcheck.sh`: every check OK. The app answers at `http://<node public IP>/` (the IP changes after every lab restart).

**Grafana and Prometheus** have no Ingress. Use SSM port forwarding (needs `session-manager-plugin`):
`aws ssm start-session --target <instance id> --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters host=<ClusterIP>,portNumber=3000,localPortNumber=3000`.
Grafana login: `admin`, with the password from Secrets Manager `dv-aibol-amantai-8254/grafana-admin-password`.

## Cost
- **24/7 estimate** (AWS Pricing Calculator, evidence `55-docs-cost-estimate.png`): EC2 t3.medium + EBS **$34.37/month** + Secrets Manager **$2.40/month** = **$36.77/month**.
- **Actually spent** (hours up × price, `COST_LOG.md`): see the running total there (about $1.4 by the end of 2026-12-13).
- No NAT gateway, no load balancer, no Elastic IP.

## Teardown (and what happens to the data)
`terraform -chdir=terraform destroy` removes **everything**, including the data:

| Resource | What happens |
|---|---|
| EC2 node + root volume | deleted |
| EBS data volume (MySQL PVC, Prometheus) | deleted |
| S3 backup bucket | the destroy step empties **every object version and delete marker**, then deletes the bucket |
| ECR repository | deleted with all images (`force_delete`) |
| Secrets Manager secrets | deleted immediately (`recovery_window_in_days = 0`) |

**Before `destroy`, download the latest backup.** S3 is deleted together with all versions, so nothing can be restored afterwards:
`aws s3 cp s3://dv-aibol-amantai-8254-backups-633116844163/<newest key under mysql/career_fair/> .`
The dump holds booth data, no passwords. Record the demo video before the destroy.

## Documentation
- Report: [REPORT.md](REPORT.md). Evidence: `docs/evidence/`, indexed in [EVIDENCE_TODO.md](EVIDENCE_TODO.md). Changes: [CHANGELOG.md](CHANGELOG.md). Rollback: [docs/rollback.md](docs/rollback.md).
- ADRs: [0001 single-node k3s](docs/adr/0001-single-node-k3s-on-ec2.md), [0002 S3 via CLI (lab SCP)](docs/adr/0002-s3-bucket-via-cli-lab-scp.md), [0003 ECR pull secret timer](docs/adr/0003-ecr-pull-secret-node-timer.md), [0004 backups](docs/adr/0004-mysql-backup-strategy.md), [0005 secret rotation](docs/adr/0005-secret-rotation.md), [0006 monitoring](docs/adr/0006-monitoring-prometheus-in-cluster.md), [0007 CD without cloud keys](docs/adr/0007-cd-without-cloud-keys.md), [0008 secrets to pods](docs/adr/0008-secrets-to-pods-sync-script.md), [0009 logging Loki + Alloy](docs/adr/0009-logging-loki-alloy.md).
- Demo video: [Google Drive](https://drive.google.com/file/d/1ybCjSssSDnTrpsauNlq6GWURibJnLhdO/view?usp=sharing). No voice-over, 2:46; I give the commentary live at the defence.

## Logs (Loki)
Grafana → Explore → datasource **Loki**:
- all app requests: `{namespace="dv-aibol-amantai-8254", app="dv-aibol-amantai-8254-app"} | json`
- one request (`X-Request-ID` response header): `{namespace="dv-aibol-amantai-8254", app="dv-aibol-amantai-8254-app"} | request_id="<id>" | json`
- errors only: `{namespace="dv-aibol-amantai-8254", level="ERROR"}`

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
