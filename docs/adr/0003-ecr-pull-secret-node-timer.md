# ADR 0003: ECR pull secret refreshed by a systemd timer on the node, not by a CronJob

- Status: accepted
- Date: 2026-12-13
- Variant: dv-aibol-amantai-8254 (k3s-1-node, image `dv-aibol-amantai-8254-app` in ECR)

## Context
k3s pulls `633116844163.dkr.ecr.us-east-1.amazonaws.com/dv-aibol-amantai-8254-app` with the image pull
Secret `dv-aibol-amantai-8254-ecr`. An ECR token (`aws ecr get-login-password`) is valid for **12 hours**,
so the Secret must be refreshed automatically. In the Learner Lab the node uses `LabInstanceProfile`
(LabRole has ECR read); no IAM changes are possible and no access keys may be stored anywhere.
The lab also **stops the instance** at the end of every session; after a break of more than 12 h the
token in the Secret is always expired when the node boots.

## Options compared
Trivy 0.77.0, `image --severity HIGH,CRITICAL --ignore-unfixed` (only findings with a fix), 2026-12-13:

| Option | Images needed | Size | HIGH/CRITICAL with a fix | In-cluster rights |
|---|---|---|---|---|
| A. CronJob in k3s | `amazon/aws-cli:2.43.7` (token) + `rancher/kubectl:v1.35.6` (Secret) | 147 MB + 18 MB = 165 MB | **14 + 21 = 35 HIGH**, 0 CRITICAL | ServiceAccount + Role (`get`/`patch` on one Secret) |
| B. systemd timer on the node | none (uses `aws` CLI 2.43.7 and `k3s kubectl` already on the node) | 0 MB | 0 new | none (node admin kubeconfig, root-only file) |

Older tags were worse (`amazon/aws-cli:2.27.0`: 199 HIGH; `rancher/kubectl:v1.34.1`: 35 HIGH + 1 CRITICAL).
`alpine/k8s` (both tools in one image) could not be pulled.

## Decision
Option **B**: `ops/node/ecr-refresh.sh` installed as `/usr/local/sbin/dv-aibol-amantai-8254-ecr-refresh`,
run by `dv-aibol-amantai-8254-ecr-refresh.timer`: **`OnBootSec=2min`** (a fresh token right after every lab
restart) and **`OnUnitActiveSec=6h`** (always at least 6 h of validity left), `Persistent=true`,
service retries on failure (k3s may still be starting). Installed and operated with
`ops/ecr_refresh.sh install|run|status` through SSM.

The token stays in a shell variable and reaches `kubectl` only through a `/dev/fd` pipe: never in argv,
a file, the journal or any output; the log line shows only its length.

## Consequences
- No extra images with 35 unfixed-in-image HIGH findings next to an app image that passes the Trivy gate;
  no Kubernetes RBAC that can write Secrets.
- The refresh does not depend on the cluster scheduler: it works right after boot, before any CronJob
  schedule would fire.
- **Known limitation:** the timer is installed through SSM (`ops/ecr_refresh.sh install`), not by the EC2
  user data, so a freshly created node needs one extra command. Moving it into user data changes
  `user_data` (the instance must be replaced or stopped), so it is done only during the planned
  `terraform destroy` → `apply` reproducibility run (evidence 54), not on the running node.
- Before a demo/defence run `ops/ecr_refresh.sh run` manually and check `ops/ecr_refresh.sh status`.
- Ideal (outside the lab): the kubelet ECR credential provider (`ecr-credential-provider`) with a
  least-privilege instance role, or IRSA on EKS; no Secret at all.
