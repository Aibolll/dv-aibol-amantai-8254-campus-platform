# ADR 0009: Logging with Grafana Loki and Grafana Alloy (variant logging_stack = loki-alloy)

- Status: accepted (deployed 2026-12-13 23:51 UTC)
- Variant: dv-aibol-amantai-8254, k3s single node, 4 GiB RAM

## Context
- **Requirements:** collect the logs of all pods into Loki, query them in Grafana, follow one `request_id`,
  and keep them for a justified retention.
- **Constraints:**
  - one t3.medium node shared with the app, MySQL and the monitoring stack;
  - no object storage for Loki: the S3 bucket is for backups only, and the lab SCP makes bucket
    management awkward (ADR 0002);
  - the hard rules: PSA restricted, non-root, nothing exposed to the internet.

## Decision
- **Loki 3.7.11, monolithic** (`-target=all`, one StatefulSet replica):
  - schema **v13** with the **tsdb** index and the **filesystem** object store, on a **2Gi PVC**
    (`local-path` on the 20 GB EBS data volume);
  - Service **ClusterIP only, no Ingress**;
  - `auth_enabled: false` (single tenant). A NetworkPolicy admits only Alloy and Grafana to port 3100;
    the app pod is refused (evidence 48).
- **Retention: 7 days** (`retention_period: 168h`, compactor `retention_enabled: true`, every 10 min,
  delete delay 2h).
  - 7 days covers an incident found after a weekend.
  - Prometheus keeps 3 days of metrics; the S3 backups keep 30 days of data.
  - The estimated volume stays far below 2Gi, and the space is on a disk that already exists, so there is
    no extra AWS cost (evidence 50).
- **Grafana Alloy v1.22.1, DaemonSet**, reads pod logs **through the Kubernetes API**
  (`loki.source.kubernetes`, ClusterRole: only `get/list/watch` on `pods` and `pods/log`):
  - every Alloy pod tails only the pods of its own node (`spec.nodeName` field selector), so a second
    node would not duplicate lines;
  - labels: `namespace`, `pod`, `container`, `app` (`app.kubernetes.io/name`), `node`. App JSON lines also
    get the `level` label;
  - **`request_id` is stored as structured metadata, not as a label**
    (`limits_config.allow_structured_metadata: true`). As a label it would create one stream per request.
    Queries still filter on it directly:
    `{namespace="dv-aibol-amantai-8254", app="dv-aibol-amantai-8254-app"} | request_id="<id>" | json`.
- **Grafana datasource** `Loki` (uid `loki`, read-only) is provisioned from git, next to Prometheus.
- **Security:**
  - both pods run under PSA **restricted**: non-root (Loki uid 10001, Alloy uid 473), read-only root FS,
    all capabilities dropped, seccomp RuntimeDefault;
  - Loki mounts no ServiceAccount token;
  - images are pinned by **digest**.

## Alternatives considered
- **Alloy reading `/var/log/pods` through hostPath.** This is the usual setup. It needs root or a hostPath
  and would require a second privileged namespace, like node-exporter (ADR 0006). The API approach needs
  no PSA exception.
  - Cost: kubelet/API load, which is negligible on one node with about 15 pods.
  - Cost: lines written while Alloy is down are re-read from the kubelet only as far as the kubelet keeps
    them.
- **Loki in simple-scalable or distributed mode with S3.** Several components and object storage are far
  beyond what one node needs.
- **ELK / OpenSearch.** JVM memory alone would not fit next to MySQL on 4 GiB. The variant also prescribes
  Loki + Alloy.

## Consequences
- **Memory:** Loki 70 MiB and Alloy 54 MiB right after start (limits 512Mi and 256Mi); the node is at
  49 %.
- **Single replica:** Loki is down during its own restart; Alloy retries, so short gaps are possible.
  Accepted for one node.
- **Secrets in logs:** no secret values were found in the collected logs (evidence 48, section 7). The
  app logs only request metadata, never headers or bodies.
- **Accepted image risk:** Alloy v1.22.1 has HIGH `GHSA-vf52-ppm4-c35w` (OpenTelemetry Collector
  gRPC/HTTP zstd decoder).
  - Why acceptable: our pipeline has **no OTLP receiver**, and port 12345 serves only the UI and health.
  - It is listed in `.trivyignore.yaml`; re-scan on the next Alloy release.
  - Loki 3.7.11: no fixable HIGH/CRITICAL.
- **Evidence:** `48-logging-request-id-query.txt`, `49-logging-request-id-grafana.png` (screenshot),
  `50-logging-loki-retention.txt`.
