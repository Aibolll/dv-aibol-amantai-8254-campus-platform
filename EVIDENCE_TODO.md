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
| 06 | `06-git-issues-list.txt` | `gh issue list --state all`: issues per block | 3 | done |
| 07 | `07-git-merged-prs.txt` | `gh pr list --state merged`: ≥ 8 merged PRs (22) | 3 | done |
| 08 | `08-git-tags-releases.txt` | `git tag -l`, `gh release list`: v0.1.0, v0.2.0 done; v1.0.0, final left | 3 | partly done |
| 09 | `09-ci-gitleaks-full-history.txt` | `gitleaks detect` over full history: no leaks | 8, 9 | done |
| 10 | `10-ci-pr-checks-green.png` | PR #9 (terraform) merged, 6 checks passed | 9, 12 | done |
| 11 | `11-ci-pr-blocked-by-gate.png` | PR #6 run 49108903016: `password-policy` red, log `FAIL weak ACCEPTED (len 19)`, other 5 checks green | 9 | done |
| 12 | `12-ci-pr-gate-fixed.png` | PR #6 run 49109359365 after the fix: all 6 checks green, status Success | 9 | done |
| 13 | `13-ci-trivy-image-scan.txt` | Trivy image scan HIGH/CRITICAL result (+ accepted exceptions) | 9 | done |
| 14 | `14-ci-pip-audit.txt` | pip-audit result | 9 | done |
| 15 | `15-ci-iac-scan.txt` | trivy config on `terraform/` and `k8s/` | 9 | partial: Dockerfile only, re-capture after terraform/ + k8s/ exist |
| 16 | `16-ci-password-policy-job.txt` | weak passwords rejected, strong accepted (min 16, no symbol) | 7, 9 | done |
| 17 | `17-iac-terraform-plan.txt` | first `terraform plan`: 44 to add, all names with prefix, secrets `(sensitive value)` | 13 | done |
| 18 | `18-iac-terraform-apply.txt` | first `terraform apply`: network, EC2, ECR, secrets created; `aws_s3_bucket` failed (Learner Lab SCP denies `s3:GetBucketObjectLockConfiguration`) | 13 | done |
| 19 | `19-iac-terraform-plan-clean.txt` | `terraform plan -detailed-exitcode` after apply: No changes, exit 0 | 13 | done |
| 20 | `20-network-vpc-subnets-routes.txt` | VPC 10.148.0.0/16, public 10.148.1.0/24 / private 10.148.2.0/24 (no auto public IP), rt-public: local + 0.0.0.0/0→IGW, rt-private: local only, 0 NAT gateways | 4 | done (note: VPC main RT has no Name tag, see open TODO 4) |
| 21 | `21-network-security-groups.txt` | SG rules: 80/443 from 0.0.0.0/0, all from 10.148.0.0/16, egress all; 0 rules for 3306/22/6443; default SG 0/0 rules | 4 | done |
| 22 | `22-network-mysql-unreachable.txt` | from the laptop to node public IP: 3306, 6443, 22 → no answer (filtered), 80 → connected | 4 | done (re-captured 16:49 UTC after hardening: SG only 80/443, main RT tagged, node healthy) |
| 23 | `23-network-node-identity-no-keys.txt` | on node via SSM: sts = assumed-role/LabRole, LabInstanceProfile via IMDSv2, IMDSv1 → 401, no credential files, 0 AWS_* key vars | 4, 8 | done |
| 24 | `24-docker-image-size-and-user.txt` | image 399 MB (was 487 MB with unused SDKs), `id` = uid=10001(app), User 10001:10001, /app read-only for the app user, only pymysql+boto3 SDKs | 5 | done |
| 25 | `25-docker-history-clean.txt` | `docker history --no-trunc` + image env: no secrets (only build args APP_VERSION/GIT_SHA; GPG_KEY = public fingerprint from the python base image) | 5, 8 | done |
| 26 | `26-docker-ecr-image-tags.txt` | ECR: tags `123c5cb7ada9` + `0.1.0` on the same digest, 0 images tagged `latest`, IMMUTABLE, scan on push COMPLETE (5 HIGH unfixed in Debian) | 5 | done |
| 27 | `27-k8s-nodes-wide.txt` | k3s v1.36.7+k3s1 enabled/active, node Ready (10.148.1.223), system pods Running, bootstrap 13:19:47→13:20:57 UTC, data volume /mnt/k3s-data, secrets-encryption | 2, 6 | done |
| 28 | `28-k8s-all-resources.txt` | `kubectl get all,ing,hpa,pvc,cm,secret -n dv-aibol-amantai-8254` | 6 | done |
| 29 | `29-k8s-ingress-curl.txt` | app reachable via public URL: `/healthz`, `/readyz`, `/info` | 6 | done |
| 30 | `30-k8s-hpa-scaling.txt` | HPA 60 %: replicas before / under load / after | 6 | done |
| 31 | `31-k8s-rolling-update-zero-errors.txt` | load tool during rollout: 0 failed requests | 6 | done |
| 32 | `32-k8s-rollback.txt` | `kubectl rollout undo` / previous tag, `/info` version before/after | 6, 12 | done |
| 33 | `33-db-mysql-version.txt` | `SELECT VERSION()` | 7 | done |
| 34 | `34-db-roles-grants.txt` | `SHOW GRANTS` for admin, app_rw, app_ro | 7 | done |
| 35 | `35-db-app_ro-insert-denied.txt` | app_ro INSERT → ERROR 1142 | 7 | done |
| 36 | `36-db-app_rw-drop-denied.txt` | app_rw DROP TABLE → ERROR 1142 | 7 | done |
| 37 | `37-db-weak-password-rejected.txt` | validate_password (length 16, special 0) rejects a weak password | 7 | done |
| 38 | `38-db-backup-cronjob-s3.txt` | CronJob `53 4 * * *`, a job run, object in S3 | 7 | done |
| 39 | `39-db-s3-lifecycle.txt` | S3 lifecycle 30 days (current + noncurrent), versioning, AES256, public access block, ownership, TLS-only policy, tags | 7, 13 | done |
| 40 | `40-db-restore-before-after.txt` | data deleted → restore from latest backup → data back | 7 | done |
| 41 | `41-secrets-manager-list.txt` | secret names in Secrets Manager (values never shown) | 8 | done |
| 42 | `42-secrets-k8s-synced.txt` | Kubernetes Secret created by sync (keys only, values masked) | 8 | done |
| 43 | `43-secrets-rotation-demo.txt` | `backup` password rotated in Secrets Manager → K8s Secret → MySQL; old one rejected (1045), new one accepted; backup + healthcheck OK | 8 | done |
| 44 | `44-monitoring-prometheus-targets.png` | Prometheus targets: app, node-exporter, mysqld-exporter UP | 10 | screenshot needed from student |
| 44 | `44-monitoring-prometheus-targets.txt` | all 6 targets up via the Prometheus API, sample queries, memory | 10 | done |
| 45 | `45-monitoring-grafana-dashboard.png` | RED, pod restarts, node CPU/mem, DB health | 10 | screenshot needed from student |
| 46 | `46-monitoring-alert-rules.txt` | 4 rules (5xx > 5 %, p95 > 600 ms, PodRestarting, MySQLDown) + `/metrics` 403 from the internet | 10 | done |
| 47 | `47-monitoring-alert-firing.png` | one alert in state Firing | 10 | screenshot needed from student |
| 47 | `47-monitoring-alert-fired.txt` | SIGTERM to PID 1 in one app pod under k6 → PodRestarting firing; k6 0.40 % failed (explained) | 10 | done |
| 48 | `48-logging-request-id-query.txt` | LogQL query following one request_id + result | 11 | todo |
| 49 | `49-logging-request-id-grafana.png` | same query in Grafana Explore | 11 | screenshot needed from student |
| 50 | `50-logging-loki-retention.txt` | Loki retention config (7 days) | 11 | todo |
| 51 | `51-ci-main-cd-run.png` | merge to main → `cd` run: build → Trivy → SBOM → attest → artifact (no ECR/deploy from GitHub, ADR 0007) | 12 | done |
| 52 | `52-ci-release-approval.png` | tag v0.2.0 → `release` run, job `deploy-production` waiting for review (Environment `production`) / approved | 12 | done |
| 52b | `52b-ci-release-deploy-plan.png` | `deploy-production` approved, job summary with the deploy plan | 12 | done |
| 53 | `53-ops-scripts-run.txt` | `ops/healthcheck.sh` (OK/FAIL per check), `ops/backup.sh`, `ops/restore.sh` usage + refusal exit codes | 2 | done |
| 54 | `54-iac-destroy-reapply.txt` | `terraform destroy` then `apply` again (reproducibility) | 13 | todo |
| 55 | `55-docs-cost-estimate.png` | AWS Pricing Calculator: EC2 $34.37 + Secrets Manager $2.40 = $36.77/month if running 24/7 | 15 | done |
| 56 | `56-iac-terraform-destroy-final.txt` | final `terraform destroy` output | 15 | todo |
| 57 | `57-git-pr2-merged-ci-green.png` | Actions: PR #2 runs green, merge to main (`d375da7`) green | 3, 12 | done |
| 58 | `58-ci-pr6-blocked-by-password-gate.txt` | PR #6: `password-policy` fail (no-digit weak accepted), `mergeStateStatus: BLOCKED` | 9 | done |
| 59 | `59-git-enforce-admins.txt` | branch protection: `enforce_admins: true`, 6 required checks | 3 | done |
| 60 | `60-ci-pr6-gate-fixed.txt` | PR #6 after fix: all checks pass, `mergeStateStatus: CLEAN` | 9 | done |
| 61 | `61-ci-pr4-actions-runs-green.png` | Actions list: PR #4 (security gates) runs green, history of green runs | 9, 12 | done |
| 62 | `62-secrets-gitleaks-pre-terraform.txt` | gitleaks before the Terraform PR: full history (16 commits) + staged index, no leaks | 8, 9 | done |
| 63 | `63-network-vpc-resource-map.png` | AWS console VPC → `dv-aibol-amantai-8254-vpc` → Resource map: 2 subnets, route tables, IGW | 4 | done |
| 64 | `64-network-sg-inbound-rules.png` | `dv-aibol-amantai-8254-sg-k3s-node` inbound: only 443 and 80 from 0.0.0.0/0 (intra-VPC rule removed 16:47 UTC); no 22, no 3306 | 4 | done (re-taken after the 16:47 UTC hardening: Inbound rules (2) = 443, 80) |
| 65 | `65-network-ec2-instance-role.png` | `dv-aibol-amantai-8254-k3s-server`: t3.medium, IAM role LabRole, IMDSv2 Required, private 10.148.1.223, 3/3 checks | 4, 8 | done |
| 66 | `66-db-s3-lifecycle-rule.png` | S3 lifecycle rule `dv-aibol-amantai-8254-expire-backups-30d`: entire bucket, expire day 30, noncurrent day 30 | 7 | done |
| 67 | `67-secrets-manager-names.png` | Secrets Manager list: 6 `dv-aibol-amantai-8254/*` names, values not shown | 8 | done |
| 68 | `68-iac-terraform-apply-s3-fix.txt` | `terraform apply` after the S3 fix: `terraform_data` takes over the existing bucket (nothing deleted) + 6 bucket settings, 7 added / 0 destroyed, outputs | 13 | done |
| 69 | `69-docker-ecr-repo.png` | ECR `dv-aibol-amantai-8254-app`: Tag immutability Immutable, Scan on push, encryption AES-256, lifecycle policy 1 rule | 5 | done |
| 70 | `70-db-s3-versioning.png` | S3 bucket Properties: Bucket Versioning Enabled, region us-east-1 | 7 | done |
| 71 | `71-docker-trivy-image-0.1.0.txt` | local Trivy 0.77.0 scan of the pushed image `123c5cb7ada9` (= 0.1.0), HIGH/CRITICAL `--ignore-unfixed` → 0, exit 0 | 5, 9 | done |
| 72 | `72-docker-ecr-images.png` | ECR console → repository `dv-aibol-amantai-8254-app` → Images: tags `0.1.0` and `123c5cb7ada9`, no `latest`, scan status | 5 | done |
| 73 | `73-k8s-manifests-dry-run.txt` | `k8s/` rendered by Kustomize (7 objects), kubeconform strict 7/7, Trivy config repo 0 HIGH/CRITICAL, `kubectl apply --dry-run=client` on the node, namespace still absent | 6, 9 | done |
| 74 | `74-db-mysql-manifests-dry-run.txt` | `ops/k8s_apply.sh --dry-run k8s/mysql`: 8 objects `created (dry run)`, namespace still absent; node pod CIDR 10.42.0.0/24 | 7 | done |
| 75 | `75-k8s-ecr-pull-secret-refresh.txt` | systemd timer on the node refreshes Secret `dv-aibol-amantai-8254-ecr` (boot + 6 h), token only as length | 6, 8 | done |
| 76 | `76-db-test-row-cleanup.txt` | app pods connect as `app_rw` (processlist); test row "Evidence Corp" of 36 deleted as admin, before/after | 7 | done |
| 77 | `77-k8s-app-browser.png` | browser: `http://<public IP>/info`, version 0.1.0, pod name | 6 | done |
| 78 | `78-db-s3-backup-object.png` | S3 console → `dv-aibol-amantai-8254-backups-633116844163` → `mysql/career_fair/…` → backup object: size, Server-side encryption, Checksum SHA-256 | 7 | done |
| 79 | `79-monitoring-grafana-provisioned.txt` | Grafana health, datasource Prometheus OK, dashboard provisioned (11 panels), anonymous 401, ClusterIP, memory | 10 | done |

## Screenshots the student must take (Claude cannot)

Already taken: 00, 05, 10, 11, 12, 51, 52, 52b, 55, 57, 61, 63, 64, 65, 66, 67, 69, 70, 72, 77, 78.

| # | File | When | Where / how |
|---|---|---|---|
| 44 | `44-monitoring-prometheus-targets.png` | after SSM port forwarding works | `aws ssm start-session --target i-03dcb2a55ca51ff6e --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters host=<prometheus ClusterIP>,portNumber=9090,localPortNumber=9090` → http://localhost:9090 → Status → Target health: all UP |
| 45 | `45-monitoring-grafana-dashboard.png` | Grafana is deployed; needs session-manager-plugin | `aws ssm start-session --target i-03dcb2a55ca51ff6e --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters host=<grafana ClusterIP>,portNumber=3000,localPortNumber=3000` → http://localhost:3000, login admin (password from the Secrets Manager console, never in the screenshot) → dashboard Career Fair Booths - dv-aibol-amantai-8254 (k3s) |
| 47 | `47-monitoring-alert-firing.png` | within 10 min after a restart (PodRestarting has a 10-min window) | Prometheus http://localhost:9090/alerts → PodRestarting FIRING (re-trigger with the same python SIGTERM command if the window passed) |
| 49 | `49-logging-request-id-grafana.png` | logging module | Grafana → Explore → Loki, request_id query |

Before every screenshot: no AWS keys, tokens, passwords or "AWS Details" panel visible. Save into `docs/evidence/` with exactly this name.

## Open TODOs in REPORT.md (numbered; tick when the section is filled)

| # | Report § | What is missing | Blocked by |
|---|---|---|---|
| 1 | 1 Architecture | Mermaid diagram (public/private marked), components, request flow | k8s manifests |
| 2 | 2 Linux operations | done (scripts, CronJob, troubleshooting, 53) | — |
| 3 | 3 Git workflow | ≥ 8 merged PRs (07), tags v0.1.0 / v0.2.0 / v1.0.0 + Releases + `CHANGELOG.md` (08), tag `final`, issues list (06) | more modules |
| 4 | 4 Cloud and network | done (main RT tagged, intra-VPC rule removed 16:47 UTC, 22 re-captured); only screenshot 64 to re-take | student |
| 5 | 5 Docker and registry | done (24, 25, 26, 69, 71, 72) | — |
| 6 | 6 Orchestration | done (27–32, 73, 75, 77) | — |
| 7 | 7 Database | done (33–40, 76, 78); MySQL server upgrade 8.4.6 → 8.4.13.1 optional | — |
| 8 | 8 Secret management | done (41, 42, 43, ECR timer); ADR "how secrets reach pods" left | docs module |
| 9 | 9 Security CI gates | re-capture 15 with `terraform/` + `k8s/` scanned | k8s manifests |
| 10 | 10 Monitoring | done (44 txt, 46, 47 txt, 79, Grafana); screenshots 44, 45, 47 left | student (SSM port forwarding) |
| 11 | 11 Logging | whole section (evidence 48–50) | logging module |
| 12 | 12 CI/CD | whole section (evidence 51, 52) | CD module |
| 13 | 13 Terraform | evidence 54 (destroy → re-apply) | end of project |
| 14 | 14 ADRs | 0003 Loki + Alloy, 0004 secrets to pods, 0005 backup strategy (0001, 0002 done) | respective modules |
| 15 | 15 Cost and teardown | COST_LOG summary, final destroy (56) | end of project |
| 16 | 16 Reflection | what went well / hard / change, external sources, AI usage | end of project |
