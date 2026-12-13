# ADR 0006: Monitoring with Prometheus in the cluster (no Alertmanager, Loki, ALB or CloudWatch)

- Status: accepted (Grafana deployment follows in a separate module; the dashboard JSON is already in git)
- Date: 2026-12-14
- Variant: dv-aibol-amantai-8254 (alert_error_rate_pct 5, alert_p95_ms 600, logging_stack loki-alloy later)

## Context
One k3s node (t3.medium, ≈ 2 GiB free before this module). The assignment needs:
- the app `/metrics`, node metrics and MySQL metrics scraped;
- at least 3 alerts (5xx > 5 %, p95 > 600 ms, plus one more), one fired on purpose;
- a dashboard exported as JSON.

Learner Lab rules: no IAM changes, limited budget, no new AWS resources in this session.

## Decision
**Components** (`k8s/monitoring/`, images checked with Trivy before apply):

| Component | Image | Size | HIGH/CRITICAL | Memory request / limit |
|---|---|---|---|---|
| Prometheus | `prom/prometheus:v3.17.0` | 119 MB | 0 | 200Mi / 512Mi |
| kube-state-metrics | `kube-state-metrics:v2.21.0` | 19 MB | 0 | 32Mi / 96Mi |
| node-exporter | `prom/node-exporter:v1.13.1` | 14 MB | 0 | 24Mi / 64Mi |
| mysqld-exporter | `prom/mysqld-exporter:v0.21.0` | 12 MB | 1 (accepted, below) | 24Mi / 64Mi |

Measured after deploy: ≈ 74 MiB in use for all four; node memory 50 %.

**Prometheus:**
- StatefulSet with a PVC of 2Gi on the data EBS volume (local-path);
- **retention 3 days / 1 GB**: enough for the demo and the defence, small disk, nothing is kept after
  `terraform destroy` anyway;
- discovers pods with **namespace Roles** (no cluster-wide pod read);
- scrapes **each app replica directly**, not through the Ingress.

**Alert rules** (`k8s/monitoring/alert-rules.yml`):
- `AppHigh5xxRate`: 5xx ratio > 5 % for 2 min;
- `AppHighP95Latency`: p95 > 0.6 s for 2 min;
- `PodRestarting`: any container restart in our namespaces in 10 min;
- `MySQLDown`: `mysql_up == 0` or the exporter down, for 1 min.

p95 comes from the default histogram buckets 0.5 s and 0.75 s; 600 ms is interpolated inside that
bucket, which is enough for an alert threshold.

**No Alertmanager:**
- firing alerts are visible in Prometheus `/alerts`, in the `ALERTS` series and in Grafana;
- saves memory, and there is no paging target in the lab;
- next step: Alertmanager → SNS e-mail.

**Access:**
- Prometheus and Grafana are ClusterIP only: no Ingress, no ALB (cost), no public port;
- from the laptop: SSM port forwarding;
- the app `/metrics` is blocked on the public Ingress (Traefik `ipAllowList` with only 127.0.0.1 → 403
  from the internet, evidence 46).

**Why not the other options:**
- CloudWatch Container Insights needs an agent role and policies (IAM) and costs per metric.
- An ALB in front of Grafana costs money and exposes it.
- Loki + Alloy (variant logging stack) is a separate module, ADR to follow.

## Exceptions and limitations
- **PSA exception:** node-exporter alone in namespace `dv-aibol-amantai-8254-node-exporter`
  (enforce privileged, warn/audit restricted). It needs read-only hostPath `/proc`, `/sys` and `/`.
  It is otherwise hardened: uid 65534, no hostNetwork/hostPID, no privilege escalation, all
  capabilities dropped. Trivy KSV-0121 is accepted in `.trivyignore.yaml` for that one file.
  Every other monitoring pod runs under PSA restricted.
- **mysqld-exporter connects as `app_ro`** (SELECT on `career_fair` only; enough for `mysql_up` and
  global status). There is no dedicated `exporter` account because that would need a new Secrets Manager
  secret (a Terraform apply), which was not wanted in this session. Collectors that need PROCESS or
  REPLICATION CLIENT are disabled. Ideal: an `exporter` account with `PROCESS, REPLICATION CLIENT`,
  `MAX_USER_CONNECTIONS 2`, its own secret.
- **Accepted image risk:** CVE-2026-78661 (HIGH, golang.org/x/net/html, fixed in 0.62.0) in
  mysqld-exporter v0.21.0, the newest release. No fixed build exists yet. The HTML parser does not process
  untrusted input in the exporter, the pod has no Ingress, and the container is non-root with a read-only
  root FS. Listed in `.trivyignore.yaml`; re-scan when a new release appears.

## Alert fired on purpose (evidence 47)
- **What was done:** SIGTERM to PID 1 in one of two app replicas while k6 sent load (`kill` is not in the
  slim image, so the signal was sent from Python).
- **Alert:** `PodRestarting` fired 7 s later.
- **Load result:** k6 counted 29 failed of 7200 requests (0.40 %).
  - An abrupt crash skips the preStop hook, which runs only when the kubelet stops a pod.
  - Traefik kept sending requests to the dying pod until readiness removed it.
  - These errors happened at the proxy, so the app counted no 5xx. Lesson: the 5xx alert is fed by app
    metrics only. Adding Traefik metrics (`traefik_service_requests_total`) would catch proxy errors.
