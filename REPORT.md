# Final Project Report — "My Service in Production"

**Course:** CSS4003 DevOps 2 · **Student:** Aibol Amantai · **Variant prefix:** `dv-aibol-amantai-8254`
**Track:** AWS Academy Learner Lab (us-east-1, `LabRole` / `LabInstanceProfile`, temporary credentials)
**Service:** Career Fair Booths · **Repository:** https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform
**Demo video:** [Google Drive](https://drive.google.com/file/d/1ybCjSssSDnTrpsauNlq6GWURibJnLhdO/view?usp=sharing) (no voice-over, 2:46, live commentary at the defence) · **Submitted commit:** tag `final` (on the merge commit of the final evidence PR)

Evidence files are in `docs/evidence/` (flat folder, `NN-<section>-<description>`), indexed in `EVIDENCE_TODO.md`.

---

## 0. Variant

| Field | Value | Where applied (files) |
|---|---|---|
| theme | Career fair booths | `README.md` (title), `app/config.py` (APP_NAME default), `app/db.py` (`Booth` model, table `booths`), `app/main.py` (`/api/booths`, `booths_total`), `.env.example`, `tests/test_app.py` |
| resource_prefix | `dv-aibol-amantai-8254` | `compose.yaml` (project/image name), `deploy/local/*`, `terraform/variables.tf` (`prefix`) → every AWS name/`Name` tag (VPC, subnets, RTs, SG, EC2, EBS, ECR, S3, Secrets Manager), `k8s/` (`namespace.yaml`, `app/`, `mysql/`, `backup/`, `monitoring/`, `logging/`) and `ops/sync_secrets.sh` → every Kubernetes name (namespaces, deployments, services, PVCs, secrets, ConfigMaps) |
| vpc_cidr | `10.148.0.0/16` | `terraform/variables.tf` (`vpc_cidr`, subnets `10.148.1.0/24` public, `10.148.2.0/24` private), `terraform/network.tf` |
| db_engine | mysql | `compose.yaml` (mysql:8.4.6), `.env.example` (DB_URL), `k8s/mysql/statefulset.yaml` (self-hosted MySQL 8.4.6 + PVC), `sql/roles.mysql.sql` |
| clickhouse_required | no | ClickHouse removed from `compose.yaml` |
| cluster | k3s-1-node | `terraform/compute.tf` (one `aws_instance`), `terraform/user_data.sh.tftpl` (k3s server), `docs/adr/0001-single-node-k3s-on-ec2.md` |
| logging_stack | loki-alloy | `k8s/logging/` (Loki 3.7.11 + Alloy v1.22.1), `k8s/monitoring/grafana/datasource.yaml` (Loki datasource), ADR 0009, evidence 48–50 |
| password_min_length | 16 | `.env.example`, `app/security.py` (DEFAULT_MIN_LENGTH=16), `app/config.py` (default 16), `ops/check_password_policy.sh` + CI job `password-policy`, `tests/test_app.py`, `sql/roles.mysql.sql` (`validate_password.length = 16`), evidence `37-db-weak-password-rejected.txt` |
| password_require_symbol | no | `app/security.py` (DEFAULT_REQUIRE_SYMBOL=False), `app/config.py` (PASSWORD_REQUIRE_SYMBOL=false), CI job `password-policy`, `sql/roles.mysql.sql` (`validate_password.special_char_count = 0`), evidence 37 |
| hpa_cpu_target | 60 | `k8s/app/hpa.yaml` (`averageUtilization: 60`), evidence 30 |
| alert_error_rate_pct | 5 | `k8s/monitoring/alert-rules.yml` (`AppHigh5xxRate` … `> 0.05`), evidence 46 |
| alert_p95_ms | 600 | `k8s/monitoring/alert-rules.yml` (`AppHighP95Latency` … `> 0.6`), evidence 46 |
| backup_cron_utc | `53 4 * * *` | `k8s/backup/cronjob.yaml` (`schedule: "53 4 * * *"`, `timeZone: Etc/UTC`), ADR 0004, evidence 38 |
| backup_retention_days | 30 | `terraform/variables.tf` (`backup_retention_days`), `terraform/registry_storage.tf` (S3 lifecycle expiration + noncurrent expiration 30 days) |

Evidence: `03-docker-compose-booths-api.txt`.

## 1. Architecture
The same diagram is in README.md: public part orange, private part green.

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

Request flow: client → SG (80) → Traefik → Service → one of 2 app pods (HPA 2–4) → MySQL over ClusterIP. A NetworkPolicy admits only pods labelled `mysql-client`. Secrets come from Secrets Manager through `ops/sync_secrets.sh` (ADR 0008). Backups go to S3 (ADR 0004). Prometheus and Grafana are reachable only through SSM port forwarding (ADR 0006).

## 2. Linux operations
**VM bootstrap (automated, no manual steps):** `terraform/user_data.sh.tftpl` runs once on first boot (`set -euo pipefail`, log `/var/log/dv-aibol-amantai-8254-bootstrap.log`): installs AWS CLI v2, enables the SSM agent, formats (only if empty) and mounts the data EBS volume at `/mnt/k3s-data` (fstab `nofail`), installs k3s `v1.36.7+k3s1` as a systemd unit **enabled at boot**, with a drop-in `RequiresMountsFor=/mnt/k3s-data`. Measured run: **13:19:47 → 13:20:57 UTC (70 s)**, node Ready (evidence `27-k8s-nodes-wide.txt`).

**Remote operations:** `ops/node_exec.sh` runs commands on the node through SSM Run Command (`set -euo pipefail`, usage message, exit code = remote exit code).

**Ops scripts** (all `set -euo pipefail`, usage on wrong arguments with exit 64, non-zero exit on failure, secrets only via mounted files / `/dev/fd`, never printed):

| Script | What it does | Exit codes |
|---|---|---|
| `ops/backup.sh` | creates a Job from CronJob `dv-aibol-amantai-8254-mysql-backup`, waits, prints S3 key, size, SHA-256 | 0 uploaded, 1 failed |
| `ops/restore.sh --verify [latest\|KEY]` | restore test on a temporary MySQL (production untouched): load, compare, delete, load again | 0 ok, 1 mismatch / failure |
| `ops/restore.sh --to-production KEY --confirm-overwrite` | break-glass restore into production | 2 refused without the flag |
| `ops/healthcheck.sh` | URL `/healthz` `/readyz`, newest backup ≤ 26 h, k3s, node, pods, MySQL ping, ECR secret age, timer, disk | number of failed checks |
| `ops/ecr_refresh.sh`, `ops/sync_secrets.sh`, `ops/k8s_apply.sh`, `ops/node_exec.sh`, `ops/load.sh` | see sections 6 and 8 | non-zero on failure |

**Scheduled backup:** Kubernetes CronJob `53 4 * * *` with `timeZone: Etc/UTC` (`k8s/backup/cronjob.yaml`, section 7).
**Troubleshooting:** README section "Troubleshooting (app is down)" (symptom → commands → what to look for).

**Evidence:** `53-ops-scripts-run.txt`. It shows `ops/healthcheck.sh` with 11 checks OK, 0 FAIL and exit 0. Wrong arguments give exit 64. `restore.sh --to-production` without `--confirm-overwrite` gives exit 2 before any call to the cluster. The production restore mode was never run on real data.

## 3. Git workflow
**Flow.** Every change starts as a GitHub Issue, is done on its own branch (`feat/…`, `ci/…`, `fix/…`, `docs/…`), goes through a Pull Request with CI, and is squash-merged into `main` on GitHub. Commit messages follow Conventional Commits (`feat:`, `fix:`, `ci:`, `docs:`, `chore:`).

| Issue | Branch | PR | Status |
|---|---|---|---|
| [#1](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/issues/1) apply Career fair booths theme | `feat/career-fair-booths-theme` | [#2](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/2) `feat: career fair booths theme` | merged (squash, `d375da7`), check `test` green (screenshot `57-git-pr2-merged-ci-green.png`) |
| [#3](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/issues/3) security gates | `ci/security-gates` | [#4](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/4) `ci: security gates (…)` | merged (squash, `b466085`), all 6 checks green |
| [#5](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/issues/5) passphrases without digits | `feat/passphrase-no-digit` | [#6](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/6) `feat: accept passphrases without digits` | **blocked** by gate `password-policy`, then fixed in the same PR (see §9); merged (squash, `b4a2482`) |
| — (evidence-only change) | `docs/evidence-11-12` | [#7](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/7) `docs: evidence 11, 12, 61 screenshots` | merged (squash, `da15a79`), all 6 checks green |
| [#8](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/issues/8) terraform infra | `feat/terraform-infra` | [#9](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/9) `feat(terraform): VPC, SG, k3s EC2, ECR, S3 backups, secrets` | merged (squash, `711826c`), all 6 checks green |
| — (docs only) | `docs/report-evidence-update` | [#10](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/10) `docs: report progress and screenshot plan` | merged (squash, `22d19e1`), all 6 checks green |
| [#11](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/issues/11) AMI owner typo + S3 bucket blocked by lab SCP | `fix/terraform-ami-owner`, `fix/terraform-s3-lab-scp` | [#12](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/12) `fix(terraform): …` (2 commits) | see §13, ADR 0002 |

Progress: **6 of ≥ 8** merged PRs (2, 4, 6, 7, 9, 10) before PR #12; issues #1, #3, #5, #8 closed by their PRs.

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

**Evidence:**
- `06-git-issues-list.txt`: 25 issues (re-captured 2026-12-14), all closed through PRs except the one of the final PR.
- `07-git-merged-prs.txt`: **31 merged PRs** before the final one, all squash-merged by Aibolll after 6 required checks.
- `08-git-tags-releases.txt`: tags and releases, `CHANGELOG.md` (Keep a Changelog).

| Tag | Commit | Release |
|---|---|---|
| `v0.1.0` | `2f36f05` (PR #16) | historical, created with `gh release create`: no pipeline existed at that commit, no assets; image `0.1.0` was built from `123c5cb` with identical app code |
| `v0.2.0` (annotated) | `c3e7fd2` (PR #40) | first release through `release.yml`: verify → build (Trivy gate) → attest → GitHub Release (image tar.gz, SBOM, Trivy report, `image-metadata.txt`, `SHA256SUMS`) → `deploy-production` approved by the student (screenshots 52, 52b) |

Order for the final release (2026-12-14):
1. `CHANGELOG.md` section `[1.0.0]`; the app code is unchanged since 0.2.0, the platform and the docs are complete.
2. Annotated tag `v1.0.0` on that merge commit → `release.yml`: verify (tag on main, CHANGELOG section) → build with the Trivy gate → attest → GitHub Release → `deploy-production`, approved by the student.
3. `ops/deploy.sh 1.0.0` under k6.
4. Evidence PR with the demo video link.
5. Tag `final` on that last commit.

| Tag | Commit | Release |
|---|---|---|
| `v1.0.0` (annotated) | `802b1a6` (PR #55) | release run [49190726169](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49190726169): all 5 jobs success; `deploy-production` approved by **Aibolll** in the browser (screenshot `83-ci-release-v1.0.0-approval.png`); image `1.0.0`, image ID `sha256:d584b8c5…41cd9a9c8` |
| `final` | merge commit of the final evidence PR | the submitted state; created after that PR is merged |

Evidence re-captured on 2026-12-14 (read-only): `06-git-issues-list.txt` (25 issues), `07-git-merged-prs.txt` (31 merged PRs before the final one, all by Aibolll), `08-git-tags-releases.txt` (3 semver tags with releases, run jobs, approvals).

## 4. Cloud and network
Defined in `terraform/network.tf` and `terraform/security_groups.tf`; design decision in `docs/adr/0001-single-node-k3s-on-ec2.md`.

| Resource | Name | CIDR / value | Route table |
|---|---|---|---|
| VPC | `dv-aibol-amantai-8254-vpc` | `10.148.0.0/16` | — |
| Public subnet (us-east-1a) | `dv-aibol-amantai-8254-public-a` | `10.148.1.0/24` | `dv-aibol-amantai-8254-rt-public`: local + `0.0.0.0/0 → IGW` |
| Private subnet (us-east-1a) | `dv-aibol-amantai-8254-private-a` | `10.148.2.0/24` | `dv-aibol-amantai-8254-rt-private`: local only |
| Internet gateway | `dv-aibol-amantai-8254-igw` | — | — |

The private subnet holds **no instances** (honest note): with a single k3s node and no NAT gateway (≈ $32/month) there is nothing to place there; it is ready for a second node. Its route table has only the local route (evidence `20-network-vpc-subnets-routes.txt`).

**Firewall rules** — security group `dv-aibol-amantai-8254-sg-k3s-node` (the VPC default SG is emptied):

| Rule | Source | Port | Why |
|---|---|---|---|
| ingress HTTP | `0.0.0.0/0` | 80/tcp | Traefik ingress, public app URL |
| ingress HTTPS | `0.0.0.0/0` | 443/tcp | Traefik ingress (TLS) |
| ingress SSH (optional) | `var.ssh_allowed_cidr` = my IP `/32`; rule absent when null | 22/tcp | admin access; default is SSM Session Manager with no open port |
| egress | `0.0.0.0/0` | all | apt, k3s installer, ECR pulls, S3 backups, Secrets Manager, SSM (no NAT/VPC endpoints; Trivy exception AWS-0104) |
| **MySQL** | **nowhere** | **3306 never opened** | DB is a ClusterIP Service inside k3s only |
| **Kubernetes API** | **nowhere** | **6443 never opened** | kubectl is used on the node via SSM |

**Node identity.** The EC2 instance uses the existing `LabInstanceProfile` (`LabRole`) via a data source; there are no `aws_iam_*` resources and no access keys on the VM. IMDSv2 is required (hop limit 2 so the in-cluster ECR token refresher can use the role).

Console screenshots: `63-network-vpc-resource-map.png` (VPC resource map: 2 subnets, route tables, IGW), `64-network-sg-inbound-rules.png` (only 443, 80 public; no 22, no 3306; re-taken after the 16:47 UTC hardening), `65-network-ec2-instance-role.png` (t3.medium, IAM role **LabRole**, **IMDSv2 Required**, private IP 10.148.1.223).

**Proof (2026-12-13, CLI and SSM Run Command):**

| Check | Result | Evidence |
|---|---|---|
| VPC, subnets, route tables | `10.148.0.0/16`; public `10.148.1.0/24` and private `10.148.2.0/24` (both without auto public IP); `rt-public` = local + `0.0.0.0/0 → igw`, `rt-private` = local only; **0 NAT gateways** | `20-network-vpc-subnets-routes.txt` |
| Security group | ingress only 80, 443 (`0.0.0.0/0`); **0 rules for 3306 / 22 / 6443**, no intra-VPC rule (removed 16:47 UTC: single node; a 2nd node would get only 6443/10250/tcp and 8472/udp from the SG itself); default SG has 0 inbound / 0 outbound rules | `21-network-security-groups.txt` |
| MySQL not reachable from the internet | re-captured with MySQL running: TCP from the student laptop to the node public IP **3306, 6443, 22 → no answer within 5 s (dropped by the SG)**, 80 → connected (Traefik); `mysql` client → `ERROR 2003`; in the cluster MySQL is ClusterIP only, nothing listens on host :3306. After hardening (16:47 UTC) the node SG has exactly two inbound rules, 80 and 443 | `22-network-mysql-unreachable.txt` (re-captured after MySQL is deployed) |
| Node identity, no keys | on the node: `sts get-caller-identity` = `assumed-role/LabRole/i-…`, `LabInstanceProfile` via IMDSv2, **IMDSv1 → HTTP 401**, no `~/.aws/credentials` / `config` for root or ubuntu, 0 `AWS_*` key variables | `23-network-node-identity-no-keys.txt` |

Remote commands run through **SSM Run Command** (`ops/node_exec.sh`): no SSH key, no port 22, no session-manager-plugin needed.

**Network hardening** (issue #25, `terraform apply` 16:47 UTC, plan: 1 added, 0 changed, 1 destroyed; no EC2/EBS/ECR change; follow-up plan `No changes`): the intra-VPC ingress rule was removed, and the VPC **main** route table (created by AWS, attached to no subnet, local route only) is now managed by `aws_default_route_table` and tagged `dv-aibol-amantai-8254-rt-main`. Every network object now carries the prefix. After the apply the node stayed Ready, `mysql-0` Running, SSM Online; 80/443 open, 3306/6443/22 closed (`22-network-mysql-unreachable.txt`).

## 5. Docker and registry
- Multi-stage `Dockerfile`, non-root user `app` (uid 10001), HEALTHCHECK on `/healthz`.
- Local dev: `compose.yaml` runs the app + MySQL 8.4.6; MySQL port is not published to the host.
- Evidence: `01-docker-compose-ps.txt`, `02-docker-compose-healthz-readyz.txt`, `03-docker-compose-booths-api.txt`.
- ECR repository `dv-aibol-amantai-8254-app` (Terraform): **Tag immutability: Immutable**, **Scan on push**, encryption **AES-256**, lifecycle policy **1 rule** (keep last 30 images) — screenshot `69-docker-ecr-repo.png`.

**Second image 0.1.1** (for the rolling-update demo): built from `main` `ab8987c1e31a` with `APP_VERSION=0.1.1`, 98.8 MB compressed layers, uid 10001, Trivy HIGH/CRITICAL `--ignore-unfixed` = 0; pushed as `0.1.1` + `ab8987c1e31a` (same digest), still no `latest` (evidence 31).

**Image `dv-aibol-amantai-8254-app` 0.1.0 (commit `123c5cb7ada9`):**

| Property | Value | Evidence |
|---|---|---|
| Build | multi-stage: `build` stage installs deps into `/venv`, runtime stage copies only `/venv` + `app/` (no compilers, no pip cache) | `Dockerfile` |
| Base | `python:3.12-slim` (Debian 13), `apt-get upgrade` for security fixes | `Dockerfile` |
| Size | **399 MB** (was 487 MB: unused `psycopg`, `clickhouse-connect`, `google-cloud-storage` removed; variant uses only MySQL + S3) | `24-docker-image-size-and-user.txt` |
| User | `USER 10001:10001` (numeric, so Kubernetes `runAsNonRoot` can verify it); `id` → `uid=10001(app) gid=10001(app)`; app code not writable | `24-docker-image-size-and-user.txt` |
| Secrets in image | none: build args are only `APP_VERSION`, `GIT_SHA`; secrets come at runtime via `*_FILE`; `.dockerignore` keeps `.env`, `terraform/`, `*.tfstate*`, keys, `.git`, `docs/` out of the build context (context = 7 entries) | `25-docker-history-clean.txt` |
| Tags in ECR | `123c5cb7ada9` (git SHA) and `0.1.0` (semver), same digest; **no `latest`**; repository is IMMUTABLE so a tag can never be overwritten | `26-docker-ecr-image-tags.txt`, screenshot `72-docker-ecr-images.png` |
| Vulnerabilities | Trivy 0.77.0 HIGH/CRITICAL with `--ignore-unfixed`: **0** (exit 0). ECR basic scan on push: 5 HIGH / 2 MEDIUM, all in Debian base packages (`util-linux`, `perl`, `dpkg`) **with no fixed version released**; they are picked up by `apt-get upgrade` on the next rebuild once Debian ships a fix | `71-docker-trivy-image-0.1.0.txt`, `26-docker-ecr-image-tags.txt` |

Push: `aws ecr get-login-password | docker login --password-stdin` (student's short-lived lab credentials; the token is never printed), then `docker push` of both tags. In CI (module 7) the same steps run on merge to `main`.

## 6. Orchestration (k3s)
**Cluster:** one k3s server on EC2 (`dv-aibol-amantai-8254-k3s-server`, t3.medium, private IP 10.148.1.223), k3s `v1.36.7+k3s1`, containerd 2.3.7, Ubuntu 24.04.5; status **Ready**; system pods (CoreDNS, Traefik, local-path-provisioner, metrics-server) Running. `default-local-storage-path` = `/mnt/k3s-data/local-path` (separate 20 GB gp3 EBS data volume `dv-aibol-amantai-8254-ebs-k3s-data`, root is a 30 GB gp3 volume), `secrets-encryption: true`. Memory after boot: 3.8 GiB total, ~2.6 GiB available. Evidence `27-k8s-nodes-wide.txt`.

**App manifests** (`k8s/`, plain YAML + Kustomize, applied with `ops/k8s_apply.sh`; deployed since 2026-12-13, see the evidence below):

| File | Object | Key settings |
|---|---|---|
| `k8s/namespace.yaml` | Namespace `dv-aibol-amantai-8254` | Pod Security Admission `enforce: restricted` (root / privileged pods are rejected) |
| `k8s/app/serviceaccount.yaml` | ServiceAccount `dv-aibol-amantai-8254-app` | `automountServiceAccountToken: false` (app never calls the K8s API) |
| `k8s/app/configmap.yaml` | ConfigMap `dv-aibol-amantai-8254-app-config` | APP_NAME, log format, `DB_URL` with the `${DB_PASSWORD}` placeholder (filled by the app from `DB_PASSWORD_FILE`, `app/config.py`), S3 bucket; no secret values |
| `k8s/app/deployment.yaml` | Deployment `dv-aibol-amantai-8254-app` | `replicas: 2`; image `…/dv-aibol-amantai-8254-app:0.1.0` (immutable ECR tag, never `latest`); requests 100m/128Mi, limits 500m/256Mi; startup + liveness `/healthz`, readiness `/readyz` (MySQL + S3); `runAsNonRoot`, uid 10001, `readOnlyRootFilesystem`, drop ALL caps, seccomp RuntimeDefault; RollingUpdate `maxSurge 1 / maxUnavailable 0` + `preStop sleep 5` for zero-error rollouts; password policy env 16 / no symbol; secrets as files from Secret `dv-aibol-amantai-8254-app-secrets` |
| `k8s/app/service.yaml` | Service `dv-aibol-amantai-8254-app` | ClusterIP, port 80 → 8000 |
| `k8s/app/ingress.yaml` | Ingress `dv-aibol-amantai-8254-app` | `ingressClassName: traefik`, no host rule (public IP changes after lab restart, no Elastic IP) |
| `k8s/app/hpa.yaml` | HPA `dv-aibol-amantai-8254-app` | `autoscaling/v2`, CPU `averageUtilization: 60`, min 2 / max 4 (4 × 256Mi fits the t3.medium budget) |

Validation (evidence `73-k8s-manifests-dry-run.txt`): `kubectl kustomize` renders 7 objects; kubeconform strict (K8s 1.34 schemas) 7/7 valid; Trivy config on the whole repo 0 HIGH/CRITICAL; `kubectl apply --dry-run=client` on the k3s node → 7 × `created (dry run)`, namespace still absent afterwards.

Pods get AWS access only through the node role: IMDSv2 with `http_put_response_hop_limit = 2` (`terraform/compute.tf`, live value checked: `HttpPutResponseHopLimit: 2`), because the extra network hop from the pod network would drop an IMDSv2 token reply with hop limit 1.

Prerequisites before the deploy: MySQL StatefulSet + Service `dv-aibol-amantai-8254-mysql` (MySQL module), Secret `dv-aibol-amantai-8254-app-secrets` from Secrets Manager and pull secret `dv-aibol-amantai-8254-ecr` (secrets module).

**ECR image pull secret (token lives 12 h).** `dv-aibol-amantai-8254-ecr` (type `kubernetes.io/dockerconfigjson`) is refreshed on the node by the systemd timer `dv-aibol-amantai-8254-ecr-refresh.timer`: 2 min after every boot (lab restarts!) and every 6 h, so a valid token always has ≥ 6 h left. The node's instance profile gets the token; it reaches `kubectl` only through a `/dev/fd` pipe, the log shows only its length (`ops/node/ecr-refresh.sh`, units in `ops/node/`, managed by `ops/ecr_refresh.sh install|run|status`). Chosen over a CronJob because the two helper images would add 35 HIGH findings (aws-cli 14 + kubectl 21) and Secret-writing RBAC: ADR `docs/adr/0003-ecr-pull-secret-node-timer.md`. Before a demo: `ops/ecr_refresh.sh run`.
**Known limitation:** the timer is installed through SSM, not by the EC2 user data (changing `user_data` needs a stopped or replaced node); it moves into user data only during the destroy → re-apply run (evidence 54).

**Load tools:** `ops/load.sh hpa|rollout` runs `grafana/k6:1.8.3` from the student laptop against the public URL (`ops/load/k6-hpa.js`: 10 then 30 users; `ops/load/k6-rollout.js`: constant 20 req/s, threshold `http_req_failed rate==0`, counts answers per app version).

**Deployed** (17:41 UTC, `ops/k8s_apply.sh k8s/app` after a server dry run): 2/2 pods Ready on the first try (image pulled with the refreshed Secret, `/readyz` = MySQL + S3 ok), uid 10001 in the pod.

| Proof | Result | Evidence |
|---|---|---|
| ECR pull secret refresh | timer installed, first run 17:39 UTC, next in 6 h; Secret type `dockerconfigjson`, token shown only as length | `75-k8s-ecr-pull-secret-refresh.txt` |
| Resources | Deployment 2/2 (image `0.1.0`), Service ClusterIP, Ingress `traefik`, HPA `cpu 2%/60%` min 2 max 4, ConfigMap, Secrets (names only), MySQL PVC | `28-k8s-all-resources.txt` |
| Reachable by URL | `http://34.229.227.252` (public IP, changes after a lab restart): `/healthz` 200, `/readyz` 200 `{db:true, storage:true}`, `/info` version 0.1.0; `POST /api/booths` → 201 through `app_rw`; answers alternate between the 2 pods | `29-k8s-ingress-curl.txt`, screenshot `77-k8s-app-browser.png` |
| App uses `app_rw` | MySQL processlist: only `app_rw` from the two app pod IPs | `76-db-test-row-cleanup.txt` |
| HPA 60 % | k6 from the laptop: 10 users → CPU 66–75 % of request → **2 → 3** replicas; 30 users → 95–140 % → **3 → 4** (max); after the load **4 → 2** after the 120 s stabilization window; 29 207 requests, 0 failed, p95 294 ms | `30-k8s-hpa-scaling.txt` |
| Rolling update, zero errors | `kubectl set image` 0.1.0 → 0.1.1 under 40 req/s: done in 16 s, **0 failed of 7200** requests, answers 1640 × 0.1.0 then 1960 × 0.1.1 | `31-k8s-rolling-update-zero-errors.txt` |
| Rollback | `kubectl rollout undo` under the same load: 13 s, **0 failed of 7200**, `/info` back to 0.1.0 (`123c5cb7ada9`); history: rev 2 = 0.1.1, rev 3 = 0.1.0 | `32-k8s-rollback.txt` |

Lesson recorded in evidence 31: the `change-cause` annotation must be set **after** `set image`, otherwise the controller copies it to the old ReplicaSet too; the old ReplicaSet label was corrected (metadata only) before the rollback. The cluster ends on 0.1.0 = the image in git, so a later `kubectl apply` changes nothing.

Rollback in one command: `ops/node_exec.sh <<< 'k3s kubectl -n dv-aibol-amantai-8254 rollout undo deploy/dv-aibol-amantai-8254-app'` (or redeploy a previous tag from git). CD with an approval gate: section 12.

## 7. Database (MySQL)
**Engine:** self-hosted MySQL **8.4.6** (LTS, official image `mysql:8.4.6`) as a StatefulSet in k3s. No RDS/Aurora.

| File | What it does |
|---|---|
| `k8s/mysql/statefulset.yaml` | StatefulSet `dv-aibol-amantai-8254-mysql`, 1 replica; PVC `dv-aibol-amantai-8254-mysql-data-…` 5 Gi on `local-path` = `/mnt/k3s-data`: a separate 20 GB gp3 EBS data volume `dv-aibol-amantai-8254-ebs-k3s-data` (`/dev/nvme1n1`), not the 30 GB root volume (`nvme0n1`), `persistentVolumeClaimRetentionPolicy: Retain`; uid 999 non-root, read-only root FS, drop ALL caps, seccomp; requests 100m/384Mi, limits 1 CPU/768Mi; probes `mysqladmin ping` (no password needed); only the root password is mounted |
| `k8s/mysql/service.yaml` | Service `dv-aibol-amantai-8254-mysql` **ClusterIP** 3306 + headless Service for the StatefulSet. No NodePort/LoadBalancer; 3306 is in no security group |
| `k8s/mysql/networkpolicy.yaml` | only pods labelled `dv-aibol-amantai-8254/mysql-client: "true"` (app, init Job, later backup/exporter) may reach 3306 |
| `k8s/mysql/configmap.yaml` | `my.cnf`: `skip-name-resolve`, utf8mb4, buffer pool 256M, max 60 connections, performance_schema off (memory), general log off |
| `k8s/mysql/init-job.yaml` | idempotent Job: checks every password against the variant policy (fails with the key name and the rule, never the value), installs `component_validate_password`, runs `sql/roles.mysql.sql` as root and `sql/schema.mysql.sql` as admin, prints the policy variables and grants |
| `sql/roles.mysql.sql` | password policy (`SET PERSIST`) + accounts + grants, see below |
| `sql/schema.mysql.sql` | table `booths` (= `app/db.py`), created by `admin`; the app's `create_all()` then issues no DDL |
| `ops/sync_secrets.sh` | on the node (SSM, instance role): Secrets Manager → Secrets `dv-aibol-amantai-8254-mysql` and `dv-aibol-amantai-8254-app-secrets`; values only in shell variables and `/dev/fd` pipes, output shows lengths only |
| `ops/k8s_apply.sh` | renders `k8s/<dir>` + ConfigMap from `sql/`, refuses to apply any Secret from git, applies on the node via SSM; `--dry-run` creates nothing |

**Password policy** (variant: min 16, symbol NOT required): `validate_password.policy=MEDIUM`, `length=16`, `mixed_case_count=1`, `number_count=1`, `special_char_count=0`, `check_user_name=ON`. The same rule is in `/api/admin/check-password`, the CI job `password-policy` and the init Job's pre-check. Generated passwords (`terraform/secrets.tf`): 24 chars, `special=false`, `min_upper/min_lower/min_numeric = 2`, so they pass.

**Accounts** (host `10.42.%` = k3s pod network only; privileges only on `career_fair.*`, no GRANT OPTION):

| Account | Privileges | Used by |
|---|---|---|
| `root` | all; host `localhost` + `10.42.%` | init Job only |
| `admin` | SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, DROP, INDEX, REFERENCES, CREATE VIEW, SHOW VIEW | schema/migrations |
| `app_rw` | SELECT, INSERT, UPDATE, DELETE (DML only) | the app (`DB_URL` in the ConfigMap) |
| `app_ro` | SELECT | Grafana / reporting |

Pre-deploy test (local Docker, network 10.42.0.0/16, throwaway passwords): policy pre-check ok, Job idempotent on re-run, weak password → Job fails with `ERROR: app-ro-password: shorter than 16 characters` (value not printed), MySQL itself → `ERROR 1819`, app_ro INSERT → `ERROR 1142`, app_rw DROP → `ERROR 1142`, app image 0.1.0 as app_rw → `/readyz` ready. Cluster dry-run: evidence `74-db-mysql-manifests-dry-run.txt`.

**Deployed on k3s** (16:25 UTC): `dv-aibol-amantai-8254-mysql-0` Running, PVC `Bound` (5 Gi, local-path), init Job `Completed`. First Job run failed with `Permission denied` on the Secret files (no `fsGroup` in the Job; the password was not printed); fixed in PR #23 (issue #22) with `fsGroup: 999`, PVC untouched.

| Proof | Result | Evidence |
|---|---|---|
| Version | `8.4.6`, MySQL Community Server - GPL, image `mysql:8.4.6` | `33-db-mysql-version.txt` |
| Accounts and grants | admin / app_rw / app_ro @ `10.42.%`, grants exactly as in the table above; root only `localhost` + `10.42.%` | `34-db-roles-grants.txt` |
| app_ro cannot write | SELECT ok; INSERT and DELETE → `ERROR 1142 … command denied` | `35-db-app_ro-insert-denied.txt` |
| app_rw cannot change the schema | INSERT ok; DROP / CREATE / ALTER TABLE → `ERROR 1142`; table still exists | `36-db-app_rw-drop-denied.txt` |
| Password policy | variables 16 / 1 / 1 / 0, MEDIUM; `Booth2026`, `careerfairbooths2026`, `CareerFairBoothsAB` → `ERROR 1819`; `CareerFairBooths2026` (no symbol) accepted, demo user dropped | `37-db-weak-password-rejected.txt` |
| Not reachable from the internet | laptop → public IP:3306 no answer, `mysql` client `ERROR 2003`; Services ClusterIP only, no NodePort/hostPort, nothing on host :3306 | `22-network-mysql-unreachable.txt` |

Evidence queries ran from a temporary client pod (`mysql-client` label, passwords via `/dev/fd`), deleted afterwards.

**Backup and restore** (ADR `docs/adr/0004-mysql-backup-strategy.md`), deployed 2026-12-13 19:24 UTC, backup and restore test run on the cluster:
- CronJob `dv-aibol-amantai-8254-mysql-backup`: `schedule: "53 4 * * *"`, `timeZone: Etc/UTC`, `concurrencyPolicy: Forbid`, `startingDeadlineSeconds: 3600`. Init `mysql:8.4.13.1` runs `mysqldump --single-transaction --no-tablespaces` as **`backup`** (`SELECT, SHOW VIEW, TRIGGER` only) → `gzip -6`; the app image uploads with boto3 and the node role (IMDSv2) to `s3://dv-aibol-amantai-8254-backups-633116844163/mysql/career_fair/YYYY/MM/DD/dv-aibol-amantai-8254-career_fair-<UTC>.sql.gz` with a SHA-256 checksum. Lifecycle 30 days on the bucket (evidence 39). PSA restricted, label `mysql-client` (NetworkPolicy).
- Restore test `ops/restore.sh --verify latest`: temporary MySQL in pod `dv-aibol-amantai-8254-restore-test` (emptyDir, random root password made in the pod, no Service, NetworkPolicy without ingress, PSA restricted, reads production only as `app_ro`).
- Local pre-test (Docker, network 10.42.0.0/16, throwaway passwords): dump as `backup` ok (2 rows, 863 B gzip); restore: 2 rows, `CHECKSUM TABLE` equal to production, delete → 0, restore again → 2, checksum identical; wrong row count → `RESULT: FAIL`, exit 1. Server dry run on the node: CronJob, NetworkPolicy and restore pod accepted under Pod Security `restricted`, nothing created.
- Image risk: `mysql:8.4.13.1` 28 HIGH (accepted in ADR 0004) vs 183 in `mysql:8.4.6`; server upgrade planned separately.

**Cluster run (2026-12-13 UTC):**

| Step | Result | Evidence |
|---|---|---|
| Secret `mysql-backup-password` | Terraform plan: 3 to add, 0 change, 0 destroy; after apply: plan No changes; `sync_secrets.sh` printed lengths only | REPORT §8 |
| init Job re-run | account `backup` created (`SELECT, SHOW VIEW, TRIGGER`); MySQL not restarted (revision `87cf5b78`, 0 restarts); PVC untouched | grants printed by the init Job (same format as `34-db-roles-grants.txt`) |
| `ops/backup.sh` | Job Complete in 21 s; 886 B gzip; 1 row; server 8.4.6; object `mysql/career_fair/2026/12/13/dv-aibol-amantai-8254-career_fair-20261213T192627Z.sql.gz` | `38-db-backup-cronjob-s3.txt`, `78-db-s3-backup-object.png` |
| restore test | `ops/restore.sh --verify latest` (details below) | `40-db-restore-before-after.txt` |
| production after the test | unchanged: 1 row, checksum 2676216972, no restart | `53-ops-scripts-run.txt` §3 |

Details of the backup run:
- the SHA-256 of the dump, `59f44427…3dccf0`, is the same in the job log, the object metadata and the checksum S3 computed itself;
- encryption is SSE-S3 (AES256) and the object has a VersionId.

Details of the restore test:
- the restore pod checked the SHA-256 before loading;
- the restored table has 1 row (max_id 2) and checksum 2676216972, the same as production read as `app_ro`;
- deleting every row in the temporary copy left 0 rows; restoring again brought back 1 row with the same checksum;
- the temporary pod was deleted afterwards.

## 8. Secret management
**Store:** AWS Secrets Manager, 7 secrets `dv-aibol-amantai-8254/{mysql-root,mysql-admin,mysql-app-rw,mysql-app-ro,mysql-backup}-password`, `app-secret-key`, `grafana-admin-password` (`terraform/secrets.tf`: `random_password`, 24/48 chars, values never in outputs; evidence `41-secrets-manager-list.txt`, names only).

**Delivery (sync script, no manual copying):** `ops/sync_secrets.sh` runs on the node through SSM; the node reads Secrets Manager with its instance profile (no keys on disk), keeps values in shell variables and hands them to `kubectl create secret … --dry-run=client -o yaml | kubectl apply` through `/dev/fd` pipes (not argv, not files). Result: `dv-aibol-amantai-8254-mysql` (4 keys) and `dv-aibol-amantai-8254-app-secrets` (2 keys), labelled `managed-by=ops-sync-secrets`; output shows lengths only (`42-secrets-k8s-synced.txt`). Pods read them as files (`*_FILE`); the MySQL pod mounts only `root-password`. `ops/k8s_apply.sh` refuses to apply any `kind: Secret` from git.

**ECR pull secret:** refreshed by a systemd timer on the node (section 6, ADR 0003).

**Rotation demo** (ADR `docs/adr/0005-secret-rotation.md`, evidence `43-secrets-rotation-demo.txt`, 2026-12-13 20:08–20:11 UTC):
the `backup` password was rotated. It is the only one whose consumer, the daily CronJob, reads it at pod start, so no user impact. The app accounts were not touched.

| Step | Command | Result |
|---|---|---|
| 1. new value in Secrets Manager | `terraform apply` with `-replace` of `random_password` **and** `aws_secretsmanager_secret_version` (both are needed because of `ignore_changes`); the plan was approved first | 2 added, 2 destroyed (a replace); new version AWSCURRENT, old version AWSPREVIOUS; still 7 secrets; next plan: No changes |
| 2. reaches the cluster | `ops/rotate_backup_password.sh`: compares hashes on the node, runs the sync, re-runs the init Job (`ALTER USER 'backup'`) | K8s Secrets updated (lengths only); `app-secrets` unchanged; MySQL not restarted |
| 3. old value is dead | login from an app pod (label `mysql-client`) | old password **rejected (MySQL 1045)**, new password **accepted** |
| 4. the service still works | `ops/backup.sh`, `ops/healthcheck.sh` | backup with the new password: 885 B, SHA-256 equal in the log, metadata and S3 checksum; healthcheck 11/11 OK |

For a leaked `app_rw` password, ADR 0005 has a runbook:
- same `-replace` pair, then sync and the init Job;
- then `kubectl rollout restart` of the app (zero-downtime rollout, `/readyz` checks the DB);
- expected impact: a few seconds of possible errors on new connections from old pods;
- the next improvement is a dual-user scheme.

Gap vs. ideal: Secrets Manager managed rotation (Lambda) is impossible in the Learner Lab without IAM, so rotation is a documented manual procedure.

How secrets reach pods, and why there is no External Secrets Operator: ADR [0008](docs/adr/0008-secrets-to-pods-sync-script.md).

## 9. Security CI gates

| Gate | Tool | Runs on | Fails on | Required check | Evidence |
|---|---|---|---|---|---|
| Secret scan | gitleaks v8.30.1, full history (`fetch-depth: 0`), values redacted | every PR + push to main | any finding | `gitleaks` | `09-ci-gitleaks-full-history.txt` |
| Image scan | Trivy 0.77.0 `image`, `--ignore-unfixed` | every PR + push to main | HIGH/CRITICAL | `trivy-image` | `13-ci-trivy-image-scan.txt`, [run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49107868050) |
| Dependency audit | pip-audit on `requirements.txt` | every PR + push to main | any known vuln | `pip-audit` | `14-ci-pip-audit.txt`, [run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49107868050) |
| IaC scan | Trivy 0.77.0 `config` (Dockerfile, compose, `terraform/`, `k8s/`) | every PR + push to main | HIGH/CRITICAL misconfig | `iac-scan` | `15-ci-iac-scan.txt`, [run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49107868050) |
| Password policy | `ops/check_password_policy.sh` → running app `/api/admin/check-password` | every PR + push to main | weak password accepted or strong rejected | `password-policy` | `16-ci-password-policy-job.txt`, [run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49107868050) |

All jobs are defined in `.github/workflows/ci.yml`. Scanner images are pinned to versions and run as plain `docker run` (no third-party marketplace actions for scanners, so a hijacked action tag cannot run in CI).

**Accepted exceptions** (`.trivyignore.yaml`, each scoped to one file with a written reason):

| ID | Severity | File | Reason |
|---|---|---|---|
| AWS-0104 | CRITICAL | `terraform/security_groups.tf` | unrestricted egress: no NAT/VPC endpoints in the lab, node must reach ECR, S3, Secrets Manager, SSM, apt over HTTPS; ingress stays restricted |
| AWS-0132 | HIGH | `terraform/registry_storage.tf` | SSE-S3 instead of a customer managed KMS key: IAM is fixed in the lab, a CMK policy cannot be scoped to a least-privilege role |

Accepted image (CVE) exceptions exist and are listed in `.trivyignore.yaml`, each with its reason: 1 for mysqld-exporter (path-scoped to `bin/mysqld_exporter`), 6 for Grafana 13.3.3 and 1 for Alloy v1.22.1. They are explained in ADR 0006 and ADR 0009 and in sections 10 and 11.

**Password policy (variant: min 16, symbol not required).** `app/security.py` requires length ≥ 16, an upper-case letter, a lower-case letter, a digit and "not a common password"; a symbol is reported (`has_symbol`) but not required (`PASSWORD_REQUIRE_SYMBOL=false`). This mirrors MySQL `validate_password` (length=16, mixed_case_count=1, number_count=1, special_char_count=0). The CI job starts the app with a throwaway `SECRET_KEY` generated inside the job (masked, never printed) and checks 6 weak examples (must be rejected, including a 15-char one and a common 16-char one) and 3 strong ones (must be accepted, including `CareerFairBooths2026` without a symbol).

**A PR blocked by a gate, and the fix — [PR #6](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/6).**

| Step | Commit | Result | Evidence |
|---|---|---|---|
| 1. Weaken the policy: drop the `has_digit` rule ("accept passphrases"), unit tests adjusted to match | `feat: accept passphrases without digits` | `test` **pass**, `password-policy` **fail**: `FAIL weak ACCEPTED (len 19): policy too loose` (`CareerFairBoothsXyz`, no digit). PR `mergeStateStatus: BLOCKED`. [failed run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49108903016) | `58-ci-pr6-blocked-by-password-gate.txt`, `11-ci-pr-blocked-by-gate.png` |
| 2. Fix: restore the digit rule (MySQL `validate_password.number_count=1` requires it, app and DB must agree) | `fix: restore digit requirement to match MySQL validate_password number_count=1` | all 6 checks **pass**, `mergeStateStatus: CLEAN`. [green run](https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/actions/runs/49109359365) | `60-ci-pr6-gate-fixed.txt`, `12-ci-pr-gate-fixed.png` |

Lesson: unit tests were changed together with the code, so they could not catch the weakening; the independent gate checks the running app against the fixed variant examples and caught it.

Green required checks on merged PRs: screenshot `10-ci-pr-checks-green.png` (PR #9 merged after 6 checks) and `61-ci-pr4-actions-runs-green.png` (Actions run history of PR #4, security gates).

## 10. Monitoring
Prometheus runs in the cluster (ADR `docs/adr/0006-monitoring-prometheus-in-cluster.md`, manifests `k8s/monitoring/`, deployed 2026-12-13 20:31 UTC).

| Item | Implementation | Evidence |
|---|---|---|
| App `/metrics` (RED) | `http_requests_total{method,route,status}` (rate, errors), histogram `http_request_duration_seconds` (duration), `db_up`, `booths_total`; every replica scraped by pod discovery | `44-monitoring-prometheus-targets.txt` |
| Node metrics | node-exporter DaemonSet: CPU, memory, disk of `/` and `/mnt/k3s-data` | 44 |
| MySQL metrics | mysqld-exporter as `app_ro` (`mysql_up` = 1) | 44 |
| Pod restarts | kube-state-metrics (`kube_pod_container_status_restarts_total`) | 44, 47 |
| Alert rules (4) | `AppHigh5xxRate` > 5 % (2 min), `AppHighP95Latency` > 600 ms (2 min), `PodRestarting`, `MySQLDown`; `promtool check rules`: SUCCESS | `46-monitoring-alert-rules.txt` |
| Alert fired on purpose | SIGTERM to PID 1 in ONE app replica under k6 load → `PodRestarting` **firing** 7 s later (`ALERTS{alertstate="firing"}`) | `47-monitoring-alert-fired.txt`, screenshot `47-monitoring-alert-firing.png` |
| `/metrics` not public | Traefik `ipAllowList` (127.0.0.1 only) on the `/metrics` path: 403 from the internet (checked from the student's PC), 200 before | 46 |
| Grafana | 13.3.3, ClusterIP only (no Ingress, SSM port forwarding), PSA restricted, non-root, admin password from Secrets Manager via `__FILE`, anonymous access off (401); datasource and dashboard provisioned from git; 258 MiB of a 512Mi limit | `79-monitoring-grafana-provisioned.txt`, screenshot `45-monitoring-grafana-dashboard.png` |
| Dashboard JSON | `k8s/monitoring/grafana/dashboard-career-fair-booths.json`, 11 panels: RED, pod restarts, node CPU / memory / disk, MySQL up, 5xx ratio | 79, 45 |
| Retention | Prometheus 3 days / 1 GB on a 2Gi PVC (small disk, demo period) | ADR 0006 |
| Footprint | ≈ 74 MiB in use for the whole stack; node memory 50 % | 44 |

Honest result of the alert test: k6 counted **29 of 7200 failed requests (0.40 %)**.
- The process died abruptly, so the preStop hook (which runs only when the kubelet stops a pod) was skipped.
- Traefik kept routing to the dying pod until readiness removed it.
- The errors happened at the proxy, so the app counted no 5xx and `AppHigh5xxRate` stayed inactive.
- Planned rollouts had 0 failures (evidence 31, 32).
- Next step: add Traefik metrics to the 5xx alert.

Accepted exceptions (ADR 0006, `.trivyignore.yaml`):
- the node-exporter namespace is the only PSA exception (read-only hostPath, KSV-0121);
- CVE-2026-78661 in mysqld-exporter v0.21.0: no fixed release yet.

Limitations:
- no Alertmanager (alerts are visible in Prometheus and Grafana); accepted 6 HIGH CVEs in `grafana/grafana:13.3.3` (ADR 0006);
- no dedicated `exporter` MySQL account (it would need a new secret).

Screenshots taken through SSM port forwarding to the ClusterIP (no Ingress):
- `44-monitoring-prometheus-targets.png`: all 6 targets UP;
- `45-monitoring-grafana-dashboard.png`: the dashboard with live data. "5xx errors per second" shows No data because there were no 5xx.

Second alert run on 2026-12-14 (app 0.2.0) for the screenshot: SIGTERM to one pod at 00:58:54 UTC → **PodRestarting FIRING at 00:59:03** (9 s), the other 3 rules inactive.
- Screenshot `47-monitoring-alert-firing.png`, details in `82-monitoring-alert-refire.txt`.
- k6: 19 failed of 3602 (0.52 %), the app itself counted no 5xx. The failures were connections refused while the dying process was still an endpoint behind Traefik. The same effect showed in the first run (29 of 7200); planned rollouts have 0 errors (evidence 81).

## 11. Logging (Loki + Alloy)
Loki 3.7.11 and Grafana Alloy v1.22.1 run in namespace `dv-aibol-amantai-8254-logging` (PSA restricted, images pinned by digest). Manifests are in `k8s/logging/`; the reasoning is in ADR [0009](docs/adr/0009-logging-loki-alloy.md).

| Item | Implementation | Evidence |
|---|---|---|
| Collection | Alloy DaemonSet reads pod logs through the Kubernetes API (no hostPath, read-only RBAC). Labels `namespace`, `pod`, `container`, `app`, `node`, `level`. Logs from all 5 namespaces arrive | 48 (sections 1, 3, 4) |
| Storage | Loki monolithic, schema v13 + tsdb, filesystem on a 2Gi PVC (EBS data volume), ClusterIP only | 48, 50 |
| request_id | the app writes one JSON line per request with `request_id` (header `X-Request-ID`, or generated). Alloy stores it as structured metadata (not a label, to avoid a stream per request) | 48 (section 5) |
| Query (also screenshot `49-logging-request-id-grafana.png`) | `{namespace="dv-aibol-amantai-8254", app="dv-aibol-amantai-8254-app"} \| request_id="dv8254-rid-235516-80d317" \| json` returns exactly one line: pod `…-dnwjp`, `GET /api/booths`, 200, 10.1 ms | 48, screenshot 49 |
| Retention | `retention_period: 168h` (7 days), compactor `retention_enabled: true` every 10 min. Justification: an incident found after a weekend plus analysis time; metrics are kept 3 days, backups 30; no extra AWS cost | 50 |
| Grafana | datasource `Loki` (uid `loki`) provisioned from git; health OK | 48 (section 2) |
| Network | NetworkPolicy: only Alloy and Grafana reach Loki:3100; the app pod is refused | 48 (section 6) |
| No secrets in logs | regex search over all collected logs: matches were only migration names, the 401 test and Loki ring "tokens"; no values | 48 (section 7) |
| Footprint | Loki 70 MiB, Alloy 54 MiB; node 49 % | 48 (section 8) |

Accepted risks:
- **Alloy HIGH `GHSA-vf52-ppm4-c35w`:** in the OTLP receiver, which is not configured (ADR 0009).
- **Single Loki replica:** short gaps are possible during its own restart.
- **No Traefik access logs:** the request_id is followed through the app log; the app is the only service in the request path that logs it.

## 12. CI/CD
ADR `docs/adr/0007-cd-without-cloud-keys.md`. Third-party actions are pinned to commit SHAs; there are no AWS keys in GitHub.

| Trigger | Workflow / jobs | Result | Permissions |
|---|---|---|---|
| PR | `ci`: test, gitleaks, pip-audit, trivy-image, iac-scan, password-policy (required checks) | merge blocked on failure (section 9) | `contents: read` |
| merge to main | `cd` (`workflow_run` of a successful `ci` push on main, builds `head_sha`): `build-image` (Trivy gate, SBOM, tar.gz, SHA256SUMS, image ID) → `attest` (Sigstore build provenance) | artifact for 14 days; no ECR push and no deploy from GitHub (Learner Lab, ADR 0007) | read; `id-token`/`attestations: write` only in `attest` |
| tag `vX.Y.Z` | `release`: `verify` (semver, on main, CHANGELOG section) → `build-image` → `attest` → `release` (GitHub Release + assets) → `deploy-production` (Environment `production`, required reviewer = student, deploy plan in the job summary) | approval recorded in GitHub; the student then runs `ops/deploy.sh X.Y.Z` | `contents: write` only in `release` |
| deploy | `ops/deploy.sh X.Y.Z`: release download, `sha256sum -c`, **image ID must equal the CI one**, push to immutable ECR, one `kubectl patch` (image + change-cause), `rollout status` | rolling update with 0 failed requests (evidence 31) | lab session credentials in env only |
| rollback | `ops/deploy.sh --rollback` (rollout undo, ≈ 13 s, evidence 32) or `ops/deploy.sh <older version>`; runbook `docs/rollback.md` | — | — |

Releases and `CHANGELOG.md` (Keep a Changelog):
- `v0.1.0` → commit `2f36f05` (PR #16). Image `0.1.0` in ECR was built from `123c5cb` with identical app code. Release created with `gh release create`, because this commit has no workflows yet.
- `v0.2.0` → the merge commit of the CD PR, the first release through the pipeline.
- `v1.0.0` → the final commit.

Evidence:

| Run | Result | Evidence |
|---|---|---|
| `cd` on main, run 49165133265 (`c3e7fd2`) | gate, build and attest green; artifact `dv-aibol-amantai-8254-app-sha-c3e7fd25a843` | `51-ci-main-cd-run.png` |
| `release` v0.2.0, run 49166325396 | all 5 jobs success | `08-git-tags-releases.txt` |
| `deploy-production` | waited for the required reviewer (screenshot taken), then approved in the browser by the student | `52-ci-release-approval.png` |
| deploy plan (job summary) | tag, commit, image ID `sha256:7920e624…fd223`, deploy and rollback commands | `52b-ci-release-deploy-plan.png` |

| `ops/deploy.sh 0.2.0` (2026-12-14 00:42–00:44 UTC) | release assets verified (SHA256SUMS, image ID `sha256:7920e624…fd223` = the image CI scanned); pushed `0.2.0` + `c3e7fd25a843` to ECR (immutable); one `kubectl patch` → revision 4; `/info` = 0.2.0 | `80-k8s-deploy-0.2.0.txt` |
| k6 during the deploy (20 it/s, 4 min) | **0 failed of 9602 requests**; answers from 0.1.0 (3234) then 0.2.0 (1567); p95 225 ms from the laptop | `81-k8s-deploy-0.2.0-k6.txt` |
| `release` v1.0.0, run 49190726169 | all 5 jobs success; `deploy-production` approved by Aibolll | `08-git-tags-releases.txt`, `83-ci-release-v1.0.0-approval.png` |
| `ops/deploy.sh 1.0.0` (2026-12-14 01:27–01:30 UTC) | assets verified (image ID `sha256:d584b8c5…41cd9a9c8`); pushed `1.0.0` + `802b1a6ee674` to ECR; **revision 5**; `/info` = 1.0.0 | `84-k8s-deploy-1.0.0.txt` |
| k6 during the deploy (20 it/s, 4 min) | **0 failed of 9602 requests**; answers from 0.2.0 (4523) then 1.0.0 (278) | `85-k8s-deploy-1.0.0-k6.txt` |

The full path works end to end, twice (v0.2.0 and v1.0.0): tag → release pipeline (Trivy gate, SBOM, attestation) → approval in the `production` Environment → `ops/deploy.sh` checks the same bits → ECR → zero-error rolling update. Rollback: `ops/deploy.sh --rollback` (`docs/rollback.md`).

## 13. Infrastructure as Code (Terraform)
Code in `terraform/` (Terraform ≥ 1.6, tested with 1.17.3; providers `hashicorp/aws` 6.75.0, `hashicorp/random` 3.9.1, pinned in the committed `.terraform.lock.hcl`). Variables and outputs are documented in `terraform/README.md`.

| What | Resource(s) | Variant / security detail |
|---|---|---|
| Network | `aws_vpc`, 2 × `aws_subnet`, `aws_internet_gateway`, 2 × `aws_route_table` (+ associations), `aws_default_route_table` (tag only), `aws_default_security_group` | `10.148.0.0/16`; private RT without internet route |
| Firewall | `aws_security_group` + `aws_vpc_security_group_*_rule` | only 80/443 public; SSH only `/32` (validated, never `0.0.0.0/0`) |
| Compute + k3s | `aws_instance` (t3.medium, Ubuntu 24.04), user-data `user_data.sh.tftpl` | `LabInstanceProfile`, IMDSv2, encrypted gp3, k3s `v1.36.7+k3s1` as systemd service |
| PVC storage | `aws_ebs_volume` + `aws_volume_attachment` | separate encrypted 20 GB gp3 for MySQL/Prometheus/Loki data |
| Registry | `aws_ecr_repository` + lifecycle policy | IMMUTABLE tags (SHA + semver, no overwrite), scan on push |
| Backups | `terraform_data.backups_bucket` (bucket created by AWS CLI, see below) + `aws_s3_bucket_versioning`, `_server_side_encryption_configuration` (AES256), `_public_access_block`, `_ownership_controls`, `_lifecycle_configuration`, `aws_s3_bucket_policy` (TLS only) | expiration **30 days** (current + noncurrent, entire bucket) |
| Secrets | `aws_secretsmanager_secret` + version, `random_password` | 7 secrets `dv-aibol-amantai-8254/*` (6 at first apply, `mysql-backup-password` added 2026-12-14 19:18 UTC: plan 3 add / 0 change / 0 destroy, then plan "No changes"), 16+ chars, no symbol; `ignore_changes` so rotation happens outside Terraform; `recovery_window_in_days = 0` for destroy/re-apply |

**Lab guardrails in code:** region validated to `us-east-1`; instance type validated to nano…large; total EBS validated ≤ 100 GB; no `aws_iam_*`; no NAT, ALB or Elastic IP.

**State:** local `terraform/terraform.tfstate`, gitignored (`*.tfstate`, `*.tfstate.*`, `.terraform/`, saved plans `tfplan`/`*.tfplan`); `.terraform.lock.hcl` is committed. State and plans contain the generated secret values, so it is never committed. An S3 backend was not used because the lab account and its bucket are temporary.

**IaC scan:** `trivy config` in CI job `iac-scan` covers `terraform/`; 0 HIGH/CRITICAL after two documented exceptions in `.trivyignore.yaml` (AWS-0104 egress, AWS-0132 CMK).

**Apply log (2026-12-13, session start 13:19 UTC).**

| Step | Result | Evidence |
|---|---|---|
| `terraform plan` | first run failed: AMI owner typo (`099720108477` instead of Canonical `099720109477`); fixed, plan **44 to add**, every name with the prefix, secrets shown as `(sensitive value)` | `17-iac-terraform-plan.txt` |
| `terraform apply tfplan` | VPC, subnets, RTs, SG, EC2, EBS, ECR, 6 secrets created; **`aws_s3_bucket` failed**: Learner Lab SCP explicitly denies `s3:GetBucketObjectLockConfiguration`, which the AWS provider reads on create and every refresh | `18-iac-terraform-apply.txt` |
| fix (ADR 0002) | bucket created/adopted by `terraform_data` + `scripts/s3_bucket.ps1` (AWS CLI, idempotent, destroy provisioner empties all versions); tainted `aws_s3_bucket.backups` removed with `terraform state rm` (state only, bucket empty: 0 versions); 6 bucket settings stay Terraform resources | `68-iac-terraform-apply-s3-fix.txt` (7 added, 0 destroyed) |
| `terraform plan -detailed-exitcode` | **No changes**, exit 0 | `19-iac-terraform-plan-clean.txt` |
| S3 settings check | lifecycle 30 d (current + noncurrent), versioning Enabled, AES256, public access block, BucketOwnerEnforced, TLS-only policy | `39-db-s3-lifecycle.txt`, `66-db-s3-lifecycle-rule.png`, `70-db-s3-versioning.png` |
| console | ECR, Secrets Manager names | `69-docker-ecr-repo.png`, `67-secrets-manager-names.png` |

`local-exec` uses PowerShell (`var.local_exec_powershell` = `PowerShell` on Windows, `pwsh` on Linux), never `bash` from PATH (on Windows that can be WSL).

_TODO: `54-iac-destroy-reapply.txt`._

## 14. Architecture decisions (ADRs)
| ADR | Decision |
|---|---|
| [0001](docs/adr/0001-single-node-k3s-on-ec2.md) | single-node k3s on one EC2 t3.medium, no NAT, MySQL inside the cluster, private subnet empty |
| [0002](docs/adr/0002-s3-bucket-via-cli-lab-scp.md) | S3 backup bucket created through the AWS CLI (`terraform_data`), because the lab SCP blocks `s3:GetBucketObjectLockConfiguration`; all bucket settings stay Terraform resources |
| [0003](docs/adr/0003-ecr-pull-secret-node-timer.md) | ECR pull secret refreshed by a systemd timer on the node (boot + every 6 h), not a CronJob: the two helper images would add 35 HIGH (aws-cli 14 + kubectl 21) and Secret-writing RBAC |
| [0004](docs/adr/0004-mysql-backup-strategy.md) | daily `mysqldump` 04:53 UTC as `backup` (read-only) → gzip → S3 (SHA-256, 30-day lifecycle); restore tested on a temporary MySQL; `mysql:8.4.13.1` (28 HIGH) accepted, server upgrade planned |
| [0005](docs/adr/0005-secret-rotation.md) | rotation of the `backup` password end to end (old one rejected 1045, new one accepted); runbook for a leaked `app_rw` password |
| [0006](docs/adr/0006-monitoring-prometheus-in-cluster.md) | Prometheus + exporters in the cluster, retention 3 days, no Alertmanager / ALB / CloudWatch; PSA exception for node-exporter only; mysqld-exporter as `app_ro`; accepted CVE |
| [0007](docs/adr/0007-cd-without-cloud-keys.md) | CD/release without cloud keys: GitHub builds, scans, signs, gates by Environment approval; the student deploys with `ops/deploy.sh` (image ID check); production would use OIDC role + ECR push + ArgoCD |
| [0008](docs/adr/0008-secrets-to-pods-sync-script.md) | secrets reach pods through a sync script on the node (instance role, `/dev/fd`), files + `*_FILE` in pods; ESO rejected without IRSA |
| [0009](docs/adr/0009-logging-loki-alloy.md) | Loki monolithic (filesystem, 7-day retention) + Alloy DaemonSet through the Kubernetes API (no hostPath, PSA restricted); request_id as structured metadata |

## 15. Cost and teardown
AWS Pricing Calculator (screenshot `55-docs-cost-estimate.png`), us-east-1, if everything ran 24/7: Amazon EC2 (t3.medium + EBS) **$34.37/month** + AWS Secrets Manager (6 secrets) **$2.40/month** = **$36.77/month** ($441.24 for 12 months). Real lab usage is far lower because the instance runs only during sessions (≈ $0.056/h up, ≈ $0.009/h stopped; see `COST_LOG.md`).

**Actually spent** (from `COST_LOG.md`, hours up × hourly price): about **$1.4** by the end of 2026-12-13, against the lab budget of $50.
Lab budget at project start: screenshot `00-cost-learner-lab-start.png` ($0.9 of $50 used).
- One t3.medium plus EBS, no NAT, no load balancer, no Elastic IP.
- Everything else (Prometheus, Grafana, backups) runs on the same node or in S3 at almost zero cost.

**Teardown:** `terraform destroy` deletes all data, including the S3 backups with every version, the ECR images and the secrets (README "Teardown"). The latest backup must be downloaded first.
- `54` (destroy → re-apply) is NOT done before the defence: a live demo comes first.

_TODO: final `terraform destroy` output (56), after the defence and the demo video._

## 16. Reflection
**What went well:**
- Every area has evidence from the real cluster, with honest numbers: 0 failed requests in rollouts, a restore test that never touches production, a rotation that proves the old password is rejected.
- Hard rules held: no secret in git (gitleaks over the full history), MySQL never reachable from the internet, no cloud keys on the node or in GitHub.

**What was hard:**
- Learner Lab limits:
  - no IAM, so no OIDC or IRSA;
  - an SCP blocks Terraform's S3 bucket read (ADR 0002);
  - sessions expire, and the public IP changes.
- Small images without tools (no `kill`, so SIGTERM was sent from Python).
- A crash test produced 29 failed requests out of 7200. A process that dies abruptly skips `preStop`; I documented this instead of hiding it.
- Fitting everything on one 4 GiB node: memory was measured, and the Grafana limit was raised.

**What I would change:**
- Two nodes or managed Kubernetes, with GitHub OIDC → ECR and GitOps (ArgoCD).
- Alertmanager with notifications.
- Traefik metrics in the 5xx alert.
- A dedicated `exporter` MySQL account.
- k3s secrets encryption.
- Loki + Alloy earlier in the project, not as the last module.

**External sources:** official documentation only. k3s, Kubernetes (Pod Security Standards, CronJob, HPA, NetworkPolicy), Traefik v3 middlewares, Prometheus and Alertmanager rules, Grafana provisioning, MySQL 8.4 `validate_password` and `mysqldump`, Terraform AWS provider, AWS Secrets Manager, SSM Session Manager and ECR, Trivy, gitleaks, GitHub Actions (environments, `workflow_run`, artifact attestations), Keep a Changelog, Semantic Versioning.

**AI usage (disclosed honestly):**
- I worked with an AI coding assistant in the terminal (Claude Code). It drafted most of the code, manifests, scripts and documents, ran the commands I allowed, and helped with diagnosis.
- I set the order of work. Every change to AWS or the cluster ran only after it showed me a plan (and the cost for AWS) and I answered "yes".
- I checked every PR and the 6 CI checks before merging, took all screenshots, and approved the production release myself.
- I can explain every file; that is the point of the defence.
- Commits are authored by me and do not mention the assistant. This section is the disclosure.
