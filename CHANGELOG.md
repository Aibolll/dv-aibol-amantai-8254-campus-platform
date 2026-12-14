# Changelog

All notable changes to Career Fair Booths (dv-aibol-amantai-8254) are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow [Semantic Versioning](https://semver.org/).
Each entry links the merged pull request.

## [Unreleased]
### Added
- Logging: Grafana Loki 3.7.11 (monolithic, 7-day retention) and Grafana Alloy v1.22.1 (DaemonSet through the
  Kubernetes API), `request_id` search, Loki datasource in Grafana, ADR 0009 ([#48], [#49]).
- Grafana 13.3.3 with the provisioned Prometheus datasource and dashboard ([#43], [#44]).
- README with the architecture diagram, ADR 0008 (how secrets reach pods), report close-out ([#46]).

### Deployed
- `0.2.0` rolled out to k3s with `ops/deploy.sh` on 2026-12-14: 0 failed of 9602 requests under k6 (evidence 80, 81).

## [0.2.0] - 2026-12-14
### Added
- CD on main: after a green `ci` run, the verified commit is built, scanned with Trivy (HIGH/CRITICAL
  gate), and published as an artifact with an SBOM, checksums and a signed build-provenance
  attestation. There is no cloud push (ADR 0007) ([#40]).
- Release on tag `v*`: the same checks, then a GitHub Release with the image tar, SBOM, Trivy report and
  `SHA256SUMS`, then the `deploy-production` job behind the `production` Environment approval.
- `ops/deploy.sh`: checks the release image ID before pushing to ECR, then does the rolling update.
  `--rollback` undoes the last rollout. `docs/rollback.md` describes the rollback paths ([#40]).
- k3s manifests: Deployment (2 replicas, probes, limits, non-root), Service, Traefik Ingress,
  HPA at 60 % CPU ([#18]).
- Image `0.1.1` built for the rolling-update demo; 0 of 7200 requests failed during the update and the
  rollback ([#28], [#29]).
- MySQL 8.4 StatefulSet with a PVC, `validate_password` set to length 16 with no symbol required, and
  least-privilege roles `admin`, `app_rw`, `app_ro` ([#20]); evidence ([#24]).
- ECR pull-secret refresh by a systemd timer on the node, k6 load scenarios, ADR 0003 ([#28]).
- MySQL backup CronJob `53 4 * * *` UTC to S3 with SHA-256, restore test on a temporary MySQL, ops scripts
  `backup.sh`, `restore.sh` and `healthcheck.sh`, ADR 0004 ([#31], [#33], [#34]).
- Rotation of the `backup` password end to end, ADR 0005 ([#36]).
- Prometheus, node-exporter, mysqld-exporter and kube-state-metrics, 4 alert rules (5xx > 5 %,
  p95 > 600 ms, PodRestarting, MySQLDown), dashboard JSON, ADR 0006 ([#38]).
### Fixed
- The MySQL init Job could not read the Secret: added `fsGroup` ([#23]).
### Security
- Removed the intra-VPC security-group rule, so 3306 is not open anywhere; tagged the main route table ([#26]).
- `/metrics` is blocked on the public Ingress with a 403 ([#38]).

## [0.1.0] - 2026-12-13
### Added
- Career fair booths theme for the API (booths, companies, attachments) ([#2]).
- CI security gates: gitleaks, Trivy image, pip-audit, IaC scan and the password-policy check
  (16 characters, no symbol required) ([#4], [#6]).
- Terraform: VPC 10.148.0.0/16 with public and private subnets, security groups, the k3s EC2 node with
  user data, ECR, the S3 backup bucket with a 30-day lifecycle, Secrets Manager placeholders ([#9], [#12]).
- Slim multi-stage image running as non-root, pushed to ECR with SHA and semver tags (`0.1.0`) ([#16]).
### Documentation
- Evidence and report progress ([#7], [#10], [#14]).

[Unreleased]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/releases/tag/v0.1.0
[#2]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/2
[#4]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/4
[#6]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/6
[#7]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/7
[#9]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/9
[#10]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/10
[#12]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/12
[#14]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/14
[#16]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/16
[#18]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/18
[#20]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/20
[#23]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/23
[#24]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/24
[#26]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/26
[#28]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/28
[#29]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/29
[#31]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/31
[#33]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/33
[#34]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/34
[#36]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/36
[#38]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/38
[#40]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/40
[#43]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/43
[#44]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/44
[#46]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/46
[#48]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/48
[#49]: https://github.com/Aibolll/dv-aibol-amantai-8254-campus-platform/pull/49
