# ADR 0001: Single-node k3s on one EC2 instance, no NAT, MySQL inside the cluster

- Status: accepted
- Date: 2026-12-13
- Variant: dv-aibol-amantai-8254 (cluster = k3s-1-node, db_engine = mysql)

## Context
The service (Career Fair Booths API + MySQL + Prometheus/Grafana + Loki/Alloy) must run on a real
Kubernetes cluster in AWS Academy Learner Lab. Constraints: ~$50 total budget, no IAM changes,
no EKS budget, sessions stop instances, max 9 instances / 32 vCPU, managed DB (RDS) forbidden.

## Decision
- One EC2 `t3.medium` (2 vCPU, 4 GiB) in the **public** subnet runs a **k3s server** installed by
  Terraform user-data (systemd unit enabled at boot, pinned version).
- Traefik (bundled with k3s) is the ingress on ports 80/443; no AWS load balancer.
- **No NAT gateway** (~$0.045/h + traffic ≈ $32/month, more than half of the budget). The private
  subnet `10.148.2.0/24` exists with a route table that has only the local route. It holds no
  instances today; it is where a second node or a DB node would go.
- **MySQL runs inside k3s** as a StatefulSet with a PVC, exposed only as a ClusterIP Service.
  Port 3306 is not opened in any security group, so the database is not reachable from the internet
  even though the node has a public IP.
- PVC data lives on a **separate encrypted EBS volume** mounted at `/mnt/k3s-data`
  (k3s `default-local-storage-path`), so it survives instance replacement.
- No Elastic IP: the public IP changes after a lab restart; nothing depends on it (k3s uses the
  private IP, the app URL is re-read after each session).

## Alternatives considered
| Option | Why not |
|---|---|
| EKS | ~$0.10/h control plane + nodes, exceeds budget; not available in the lab |
| k3s node in private subnet + NAT / ALB | NAT ≈ $32/month, ALB ≈ $16/month: too expensive for the lab |
| RDS MySQL | forbidden by the assignment (Database area = 0) |
| 3 nodes (HA) | not required by the variant, triples cost |

## Consequences
- (+) Cheap (~$0.056/h while running), simple, reproducible with `terraform apply`.
- (−) Single point of failure: if the node dies, the service is down until it is replaced
  (data survives on the EBS data volume and in S3 backups).
- (−) The node has a public IP; mitigated by the security group (only 80/443, SSH only from one /32
  or none at all with SSM) and IMDSv2.
- (−) Unrestricted egress (no NAT/VPC endpoints) — documented Trivy exception AWS-0104.
