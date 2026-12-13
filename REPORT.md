# Final Project Report — "My Service in Production"

**Course:** CSS4003 DevOps 2 · **Student:** Aibol Amantai · **Variant prefix:** `dv-aibol-amantai-8254`
**Service:** Career Fair Booths · **Repository:** https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform
**Demo video:** _TODO_ · **Submitted commit:** tag `final` (_TODO_)

Evidence files are in `docs/evidence/` (flat folder, `NN-<section>-<description>`), indexed in `EVIDENCE_TODO.md`.

---

## 0. Variant

| Field | Value | Where applied (files) |
|---|---|---|
| theme | Career fair booths | `README.md` (title), `app/config.py` (APP_NAME default), `app/db.py` (`Booth` model, table `booths`), `app/main.py` (`/api/booths`, `booths_total`), `.env.example`, `tests/test_app.py` |
| resource_prefix | `dv-aibol-amantai-8254` | `compose.yaml` (project/image name), `deploy/local/*`, _TODO: terraform/, k8s/_ |
| vpc_cidr | `10.148.0.0/16` | _TODO: terraform/_ |
| db_engine | mysql | `compose.yaml` (mysql:8.4.6), `.env.example` (DB_URL), _TODO: k8s/ StatefulSet, sql/roles.mysql.sql_ |
| clickhouse_required | no | ClickHouse removed from `compose.yaml` |
| cluster | k3s-1-node | _TODO: terraform/ user-data_ |
| logging_stack | loki-alloy | _TODO_ |
| password_min_length | 16 | `.env.example` (PASSWORD_MIN_LENGTH=16), _TODO: app/security.py, MySQL validate_password, CI job_ |
| password_require_symbol | no | _TODO: app/security.py, MySQL validate_password.special_char_count=0, CI job_ |
| hpa_cpu_target | 60 | _TODO: k8s/ HPA_ |
| alert_error_rate_pct | 5 | _TODO: Prometheus rules_ |
| alert_p95_ms | 600 | _TODO: Prometheus rules_ |
| backup_cron_utc | `53 4 * * *` | _TODO: k8s/ CronJob_ |
| backup_retention_days | 30 | _TODO: terraform/ S3 lifecycle_ |

Evidence: `03-docker-compose-booths-api.txt`.

## 1. Architecture
_TODO: Mermaid diagram (public/private marked), components, request flow._

## 2. Linux operations
_TODO: ops/backup.sh, ops/restore.sh, ops/healthcheck.sh, CronJob, user-data bootstrap, troubleshooting._

## 3. Git workflow
_TODO: branch protection, issues → branches → PRs, conventional commits, tags/releases, CHANGELOG._

## 4. Cloud and network
_TODO: VPC, subnets, route tables, firewall rule table (rule, source, port, why), MySQL unreachable proof, instance profile._

## 5. Docker and registry
- Multi-stage `Dockerfile`, non-root user `app` (uid 10001), HEALTHCHECK on `/healthz`.
- Local dev: `compose.yaml` runs the app + MySQL 8.4.6; MySQL port is not published to the host.
- Evidence: `01-docker-compose-ps.txt`, `02-docker-compose-healthz-readyz.txt`, `03-docker-compose-booths-api.txt`.
- _TODO: image size, `id`, ECR tags (SHA + semver)._

## 6. Orchestration (k3s)
_TODO_

## 7. Database (MySQL)
_TODO_

## 8. Secret management
_TODO_

## 9. Security CI gates

| Gate | Tool | Runs on | Fails on | Required check | Evidence |
|---|---|---|---|---|---|
| Secret scan | gitleaks | every PR | any finding | _TODO_ | |
| Image scan | Trivy | every PR | HIGH/CRITICAL | _TODO_ | |
| Dependency audit | pip-audit | every PR | known vuln | _TODO_ | |
| IaC scan | trivy config | every PR | HIGH/CRITICAL misconfig | _TODO_ | |
| Password policy | check-password | every PR | weak password accepted | _TODO_ | |

## 10. Monitoring
_TODO_

## 11. Logging (Loki + Alloy)
_TODO_

## 12. CI/CD
_TODO_

## 13. Infrastructure as Code (Terraform)
_TODO_

## 14. Architecture decisions (ADRs)
_TODO: links to docs/adr/0001-…0004-…_

## 15. Cost and teardown
_TODO: Pricing Calculator estimate, COST_LOG.md summary, terraform destroy output._

## 16. Reflection
_TODO: what went well, what was hard, what I would change, external sources used, AI usage._
