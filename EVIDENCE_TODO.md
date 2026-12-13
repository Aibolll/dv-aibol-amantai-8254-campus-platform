# Evidence TODO — dv-aibol-amantai-8254 (Career Fair Booths)

Rules:
- All files go into ONE flat folder `docs/evidence/` (no subfolders).
- Name: `NN-<section>-<description>.txt|.png`, NN sequential. Numbers below are reserved in advance.
- `.txt`: line 1 = command, line 2 = date/time UTC, then output; secrets masked as `***`.
  Make them with `ops/evidence.sh NN-<section>-<description> '<command>'`.
- `.png`: screenshots taken by the student, saved under the exact name given here.
- Status: **done** / **todo** / **screenshot needed from student**.
- "Report §" = section of `REPORT.md`.

| # | File | What it shows | Report § | Status |
|---|---|---|---|---|
| 00 | `00-cost-learner-lab-start.png` | Learner Lab at project start: used $0.9 of $50, us-east-1 | 15 | done |
| 01 | `01-docker-compose-ps.txt` | compose: app + MySQL 8.4 healthy, MySQL port not published | 5 | done |
| 02 | `02-docker-compose-healthz-readyz.txt` | local `/healthz` 200, `/readyz` 200 (db+storage) | 5 | done |
| 03 | `03-docker-compose-booths-api.txt` | theme: POST/GET `/api/booths`, `/info` app = Career Fair Booths | 0, 5 | done |
| 04 | `04-git-branch-protection.txt` | `gh api .../branches/main/protection`: PR required, 1 check, no force-push | 3 | done |
| 05 | `05-git-branch-protection.png` | GitHub Settings → Branches → rule for `main` | 3 | done |
| 06 | `06-git-issues-list.txt` | `gh issue list --state all`: issues per block | 3 | todo |
| 07 | `07-git-merged-prs.txt` | `gh pr list --state merged`: ≥ 8 merged PRs | 3 | todo |
| 08 | `08-git-tags-releases.txt` | `git tag -l`, `gh release list`: v0.1.0, v0.2.0, v1.0.0, final | 3 | todo |
| 09 | `09-ci-gitleaks-full-history.txt` | `gitleaks detect` over full history: no leaks | 8, 9 | done |
| 10 | `10-ci-pr-checks-green.png` | PR page with all required checks green | 9, 12 | screenshot needed from student |
| 11 | `11-ci-pr-blocked-by-gate.png` | PR #6 run 49108903016: `password-policy` red, log `FAIL weak ACCEPTED (len 19)`, other 5 checks green | 9 | done |
| 12 | `12-ci-pr-gate-fixed.png` | PR #6 run 49109359365 after the fix: all 6 checks green, status Success | 9 | done |
| 13 | `13-ci-trivy-image-scan.txt` | Trivy image scan HIGH/CRITICAL result (+ accepted exceptions) | 9 | done |
| 14 | `14-ci-pip-audit.txt` | pip-audit result | 9 | done |
| 15 | `15-ci-iac-scan.txt` | trivy config on `terraform/` and `k8s/` | 9 | partial: Dockerfile only, re-capture after terraform/ + k8s/ exist |
| 16 | `16-ci-password-policy-job.txt` | weak passwords rejected, strong accepted (min 16, no symbol) | 7, 9 | done |
| 17 | `17-iac-terraform-plan.txt` | first `terraform plan` (all names with prefix) | 13 | todo |
| 18 | `18-iac-terraform-apply.txt` | `terraform apply` output (outputs, secrets masked) | 13 | todo |
| 19 | `19-iac-terraform-plan-clean.txt` | `terraform plan` after apply: No changes | 13 | todo |
| 20 | `20-network-vpc-subnets-routes.txt` | VPC 10.148.0.0/16, public/private subnets, route tables | 4 | todo |
| 21 | `21-network-security-groups.txt` | SG rules: only 80/443 public, SSH from my IP / SSM, no 3306 | 4 | todo |
| 22 | `22-network-mysql-unreachable.txt` | connection to MySQL 3306 from laptop fails | 4 | todo |
| 23 | `23-network-node-identity-no-keys.txt` | on node: `aws sts get-caller-identity` = LabRole, no `~/.aws/credentials` | 4, 8 | todo |
| 24 | `24-docker-image-size-and-user.txt` | image size, `id` inside container = non-root | 5 | todo |
| 25 | `25-docker-history-clean.txt` | `docker history --no-trunc`: no secrets | 5, 8 | todo |
| 26 | `26-docker-ecr-image-tags.txt` | ECR images tagged with git SHA + semver, no `latest` deployed | 5 | todo |
| 27 | `27-k8s-nodes-wide.txt` | `kubectl get nodes -o wide` (k3s on EC2) | 6 | todo |
| 28 | `28-k8s-all-resources.txt` | `kubectl get all,ing,hpa,pvc,cm,secret -n dv-aibol-amantai-8254` | 6 | todo |
| 29 | `29-k8s-ingress-curl.txt` | app reachable via public URL: `/healthz`, `/readyz`, `/info` | 6 | todo |
| 30 | `30-k8s-hpa-scaling.txt` | HPA 60 %: replicas before / under load / after | 6 | todo |
| 31 | `31-k8s-rolling-update-zero-errors.txt` | load tool during rollout: 0 failed requests | 6 | todo |
| 32 | `32-k8s-rollback.txt` | `kubectl rollout undo` / previous tag, `/info` version before/after | 6, 12 | todo |
| 33 | `33-db-mysql-version.txt` | `SELECT VERSION()` | 7 | todo |
| 34 | `34-db-roles-grants.txt` | `SHOW GRANTS` for admin, app_rw, app_ro | 7 | todo |
| 35 | `35-db-app_ro-insert-denied.txt` | app_ro INSERT → ERROR 1142 | 7 | todo |
| 36 | `36-db-app_rw-drop-denied.txt` | app_rw DROP TABLE → ERROR 1142 | 7 | todo |
| 37 | `37-db-weak-password-rejected.txt` | validate_password (length 16, special 0) rejects a weak password | 7 | todo |
| 38 | `38-db-backup-cronjob-s3.txt` | CronJob `53 4 * * *`, a job run, object in S3 | 7 | todo |
| 39 | `39-db-s3-lifecycle.txt` | S3 lifecycle 30 days, versioning, public access block, encryption | 7 | todo |
| 40 | `40-db-restore-before-after.txt` | data deleted → restore from latest backup → data back | 7 | todo |
| 41 | `41-secrets-manager-list.txt` | secret names in Secrets Manager (values never shown) | 8 | todo |
| 42 | `42-secrets-k8s-synced.txt` | Kubernetes Secret created by sync (keys only, values masked) | 8 | todo |
| 43 | `43-secrets-rotation-demo.txt` | password rotated → reaches the app → `/readyz` still 200 | 8 | todo |
| 44 | `44-monitoring-prometheus-targets.png` | Prometheus targets: app, node-exporter, mysqld-exporter UP | 10 | screenshot needed from student |
| 45 | `45-monitoring-grafana-dashboard.png` | RED, pod restarts, node CPU/mem, DB health | 10 | screenshot needed from student |
| 46 | `46-monitoring-alert-rules.txt` | rules: 5xx > 5 %, p95 > 600 ms, + 1 more | 10 | todo |
| 47 | `47-monitoring-alert-firing.png` | one alert in state Firing | 10 | screenshot needed from student |
| 48 | `48-logging-request-id-query.txt` | LogQL query following one request_id + result | 11 | todo |
| 49 | `49-logging-request-id-grafana.png` | same query in Grafana Explore | 11 | screenshot needed from student |
| 50 | `50-logging-loki-retention.txt` | Loki retention config (7 days) | 11 | todo |
| 51 | `51-ci-main-deploy-run.png` | merge to main → build → ECR push → deploy run | 12 | screenshot needed from student |
| 52 | `52-ci-release-approval.png` | tag v* → prod Environment waiting for approval / approved | 12 | screenshot needed from student |
| 53 | `53-ops-scripts-run.txt` | `ops/healthcheck.sh`, `ops/backup.sh`, usage + exit codes | 2 | todo |
| 54 | `54-iac-destroy-reapply.txt` | `terraform destroy` then `apply` again (reproducibility) | 13 | todo |
| 55 | `55-docs-cost-estimate.png` | AWS Pricing Calculator estimate | 15 | screenshot needed from student |
| 56 | `56-iac-terraform-destroy-final.txt` | final `terraform destroy` output | 15 | todo |
| 57 | `57-git-pr2-merged-ci-green.png` | Actions: PR #2 runs green, merge to main (`d375da7`) green | 3, 12 | done |
| 58 | `58-ci-pr6-blocked-by-password-gate.txt` | PR #6: `password-policy` fail (no-digit weak accepted), `mergeStateStatus: BLOCKED` | 9 | done |
| 59 | `59-git-enforce-admins.txt` | branch protection: `enforce_admins: true`, 6 required checks | 3 | done |
| 60 | `60-ci-pr6-gate-fixed.txt` | PR #6 after fix: all checks pass, `mergeStateStatus: CLEAN` | 9 | done |
| 61 | `61-ci-pr4-actions-runs-green.png` | Actions list: PR #4 (security gates) runs green, history of green runs | 9, 12 | done |
| 62 | `62-secrets-gitleaks-pre-terraform.txt` | gitleaks before the Terraform PR: full history (16 commits) + staged index, no leaks | 8, 9 | done |
| 63 | `63-network-vpc-resource-map.png` | AWS console VPC → `dv-aibol-amantai-8254-vpc` → Resource map: 2 subnets, 2 route tables, IGW | 4 | screenshot needed from student (after apply) |
| 64 | `64-network-sg-inbound-rules.png` | EC2 → Security Groups → `dv-aibol-amantai-8254-sg-k3s-node` → Inbound rules: only 80, 443 (+ VPC CIDR), no 3306 | 4 | screenshot needed from student (after apply) |
| 65 | `65-network-ec2-instance-role.png` | EC2 → `dv-aibol-amantai-8254-k3s-server` → Details/Security: IAM role LabRole, IMDSv2 Required, private + public IP | 4, 8 | screenshot needed from student (after apply) |
| 66 | `66-db-s3-lifecycle-rule.png` | S3 → `dv-aibol-amantai-8254-backups-…` → Management: lifecycle rule 30 days; Properties: versioning on, encryption | 7 | screenshot needed from student (after apply) |
| 67 | `67-secrets-manager-names.png` | Secrets Manager list: 6 `dv-aibol-amantai-8254/*` names. **Do NOT click "Retrieve secret value"** | 8 | screenshot needed from student (after apply) |

## Screenshots the student must take (Claude cannot)

| # | File | When | Where / how |
|---|---|---|---|
| 10 | `10-ci-pr-checks-green.png` | **now** | https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/9 → scroll to the checks box (6 green, "Merged") |
| 63 | `63-network-vpc-resource-map.png` | after `terraform apply` | see table above |
| 64 | `64-network-sg-inbound-rules.png` | after `terraform apply` | see table above |
| 65 | `65-network-ec2-instance-role.png` | after `terraform apply` | see table above |
| 66 | `66-db-s3-lifecycle-rule.png` | after `terraform apply` | see table above |
| 67 | `67-secrets-manager-names.png` | after `terraform apply` | names only, never the values |
| 44 | `44-monitoring-prometheus-targets.png` | monitoring module | Prometheus → Status → Targets |
| 45 | `45-monitoring-grafana-dashboard.png` | monitoring module | Grafana → dashboard Career Fair Booths |
| 47 | `47-monitoring-alert-firing.png` | monitoring module | Prometheus/Grafana alerts, one Firing |
| 49 | `49-logging-request-id-grafana.png` | logging module | Grafana → Explore → Loki, request_id query |
| 51 | `51-ci-main-deploy-run.png` | CD module | Actions → run on main: build → ECR push → deploy |
| 52 | `52-ci-release-approval.png` | release (tag v*) | Actions → run waiting for "prod" approval / approved |
| 55 | `55-docs-cost-estimate.png` | any time | AWS Pricing Calculator estimate (t3.medium, 50 GB gp3, 1 IPv4, 6 secrets) |

Before every screenshot: no AWS keys, tokens, passwords or "AWS Details" panel visible. Save into `docs/evidence/` with exactly this name.

## Open TODOs in REPORT.md (numbered; tick when the section is filled)

| # | Report § | What is missing | Blocked by |
|---|---|---|---|
| 1 | 1 Architecture | Mermaid diagram (public/private marked), components, request flow | k8s manifests |
| 2 | 2 Linux operations | `ops/backup.sh`, `ops/restore.sh`, `ops/healthcheck.sh`, CronJob, user-data bootstrap, troubleshooting (evidence 53) | MySQL module |
| 3 | 3 Git workflow | ≥ 8 merged PRs (07), tags v0.1.0 / v0.2.0 / v1.0.0 + Releases + `CHANGELOG.md` (08), tag `final`, issues list (06) | more modules |
| 4 | 4 Cloud and network | evidence 20, 21, 22, 23 | `terraform apply` (AWS keys) |
| 5 | 5 Docker and registry | image size + `id` (24), `docker history` (25), ECR tags SHA + semver (26) | ECR push (AWS keys) |
| 6 | 6 Orchestration | whole section (evidence 27–32) | apply + k8s manifests |
| 7 | 7 Database | whole section (evidence 33–40) | MySQL module |
| 8 | 8 Secret management | whole section (evidence 41–43) | secrets module |
| 9 | 9 Security CI gates | re-capture 15 with `terraform/` + `k8s/` scanned | k8s manifests |
| 10 | 10 Monitoring | whole section (evidence 44–47) | monitoring module |
| 11 | 11 Logging | whole section (evidence 48–50) | logging module |
| 12 | 12 CI/CD | whole section (evidence 51, 52) | CD module |
| 13 | 13 Terraform | evidence 17, 18, 19, 54 | `terraform plan/apply` (AWS keys) |
| 14 | 14 ADRs | 0002 Loki + Alloy, 0003 secrets to pods, 0004 backup strategy | respective modules |
| 15 | 15 Cost and teardown | Pricing Calculator screenshot (55), COST_LOG summary, final destroy (56) | end of project |
| 16 | 16 Reflection | what went well / hard / change, external sources, AI usage | end of project |
