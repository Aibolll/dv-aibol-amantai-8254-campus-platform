# Final Project Report — "My Service in Production"

**Course:** CSS4003 DevOps 2 · **Student:** Aibol Amantai · **Variant prefix:** `dv-aibol-amantai-8254`
**Track:** AWS Academy Learner Lab (us-east-1, `LabRole` / `LabInstanceProfile`, temporary credentials)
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
| password_min_length | 16 | `.env.example`, `app/security.py` (DEFAULT_MIN_LENGTH=16), `app/config.py` (default 16), `ops/check_password_policy.sh` + CI job `password-policy`, `tests/test_app.py`, _TODO: MySQL validate_password_ |
| password_require_symbol | no | `app/security.py` (DEFAULT_REQUIRE_SYMBOL=False), `app/config.py` (PASSWORD_REQUIRE_SYMBOL=false), CI job `password-policy`, _TODO: MySQL validate_password.special_char_count=0_ |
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
**Flow.** Every change starts as a GitHub Issue, is done on its own branch (`feat/…`, `ci/…`, `fix/…`, `docs/…`), goes through a Pull Request with CI, and is squash-merged into `main` on GitHub. Commit messages follow Conventional Commits (`feat:`, `fix:`, `ci:`, `docs:`, `chore:`).

| Issue | Branch | PR | Status |
|---|---|---|---|
| [#1](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/issues/1) apply Career fair booths theme | `feat/career-fair-booths-theme` | [#2](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/2) `feat: career fair booths theme` | merged (squash, `d375da7`), check `test` green (screenshot `57-git-pr2-merged-ci-green.png`) |
| [#3](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/issues/3) security gates | `ci/security-gates` | [#4](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/4) `ci: security gates (…)` | merged (squash, `b466085`), all 6 checks green |
| [#5](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/issues/5) passphrases without digits | `feat/passphrase-no-digit` | [#6](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/6) `feat: accept passphrases without digits` | **blocked** by gate `password-policy`, then fixed in the same PR (see §9) |

**Branch protection on `main`** (set via GitHub API, evidence `04-git-branch-protection.txt`, screenshot `05-git-branch-protection.png`):

| Rule | Value | Why |
|---|---|---|
| Pull request required before merge | yes | no direct pushes; every change is visible and reviewable |
| Required status checks | `test`, `gitleaks`, `pip-audit`, `trivy-image`, `iac-scan`, `password-policy` | any red check blocks the merge |
| Enforce for administrators (`enforce_admins`) | yes | the repo owner (admin) cannot bypass the rules either (evidence `59-git-enforce-admins.txt`) |
| Branch must be up to date (strict) | yes | checks run on the code that actually lands in `main` |
| Conversation resolution required | yes | review comments cannot be ignored |
| Force-push | blocked | history of `main` cannot be rewritten |
| Branch deletion | blocked | `main` cannot be deleted |

Note: the project has one developer, so the required number of approving reviews is 0 (GitHub does not allow approving your own PR); the PR + required checks are the gate.

**Secret hygiene.** `.gitignore` covers `.env`, `*.tfstate*`, `*.tfvars`, `.terraform/`, `*.pem`, `*.key`, kubeconfig/`k3s.yaml`, `.aws/`, `credentials` from the start. Before each push `gitleaks detect` is run over the full history (locally via the `zricethezav/gitleaks` image): **no leaks found** (evidence `09-ci-gitleaks-full-history.txt`); from PR #3 on, the same scan runs in CI as a required check.

_TODO: ≥ 8 merged PRs (`07-git-merged-prs.txt`), tags v0.1.0 / v0.2.0 / v1.0.0 + Releases + `CHANGELOG.md` (`08-git-tags-releases.txt`), tag `final`._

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
| Secret scan | gitleaks v8.30.1, full history (`fetch-depth: 0`), values redacted | every PR + push to main | any finding | `gitleaks` | `09-ci-gitleaks-full-history.txt` |
| Image scan | Trivy 0.77.0 `image`, `--ignore-unfixed` | every PR + push to main | HIGH/CRITICAL | `trivy-image` | `13-ci-trivy-image-scan.txt`, [run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49107868050) |
| Dependency audit | pip-audit on `requirements.txt` | every PR + push to main | any known vuln | `pip-audit` | `14-ci-pip-audit.txt`, [run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49107868050) |
| IaC scan | Trivy 0.77.0 `config` (Dockerfile, compose, `terraform/`, `k8s/`) | every PR + push to main | HIGH/CRITICAL misconfig | `iac-scan` | `15-ci-iac-scan.txt`, [run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49107868050) |
| Password policy | `ops/check_password_policy.sh` → running app `/api/admin/check-password` | every PR + push to main | weak password accepted or strong rejected | `password-policy` | `16-ci-password-policy-job.txt`, [run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49107868050) |

All jobs are defined in `.github/workflows/ci.yml`. Scanner images are pinned to versions and run as plain `docker run` (no third-party marketplace actions for scanners, so a hijacked action tag cannot run in CI).

**Accepted exceptions:** none. The file `.trivyignore` exists and requires ID, reason, owner and review date for every entry.

**Password policy (variant: min 16, symbol not required).** `app/security.py` requires length ≥ 16, an upper-case letter, a lower-case letter, a digit and "not a common password"; a symbol is reported (`has_symbol`) but not required (`PASSWORD_REQUIRE_SYMBOL=false`). This mirrors MySQL `validate_password` (length=16, mixed_case_count=1, number_count=1, special_char_count=0). The CI job starts the app with a throwaway `SECRET_KEY` generated inside the job (masked, never printed) and checks 6 weak examples (must be rejected, including a 15-char one and a common 16-char one) and 3 strong ones (must be accepted, including `CareerFairBooths2026` without a symbol).

**A PR blocked by a gate, and the fix — [PR #6](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/6).**

| Step | Commit | Result | Evidence |
|---|---|---|---|
| 1. Weaken the policy: drop the `has_digit` rule ("accept passphrases"), unit tests adjusted to match | `feat: accept passphrases without digits` | `test` **pass**, `password-policy` **fail**: `FAIL weak ACCEPTED (len 19): policy too loose` (`CareerFairBoothsXyz`, no digit). PR `mergeStateStatus: BLOCKED`. [failed run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49108903016) | `58-ci-pr6-blocked-by-password-gate.txt`, `11-ci-pr-blocked-by-gate.png` |
| 2. Fix: restore the digit rule (MySQL `validate_password.number_count=1` requires it, app and DB must agree) | `fix: restore digit requirement to match MySQL validate_password number_count=1` | all 6 checks **pass**, `mergeStateStatus: CLEAN`. [green run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49109359365) | `60-ci-pr6-gate-fixed.txt`, `12-ci-pr-gate-fixed.png` |

Lesson: unit tests were changed together with the code, so they could not catch the weakening; the independent gate checks the running app against the fixed variant examples and caught it.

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
