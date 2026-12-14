# Cost log — dv-aibol-amantai-8254 (AWS Academy Learner Lab, us-east-1)

The Learner Lab spend counter lags by hours, so I keep my own estimate:
hours running × on-demand price. Lab budget ≈ $50 (check the Lab Readme).

Reference prices (us-east-1, on-demand, verify in AWS Pricing Calculator):
| Item | Price |
|---|---|
| EC2 t3.medium | ~$0.0416 / h |
| Public IPv4 address | $0.005 / h |
| EBS gp3 | ~$0.08 / GB-month (≈ $0.00011 / GB-h) |
| S3 Standard | ~$0.023 / GB-month |
| ECR storage | $0.10 / GB-month |
| Secrets Manager | $0.40 / secret-month |
| NAT gateway / ALB | not used (would be ~$0.045 / h + ~$0.0225 / h) |

**Estimate for the Terraform stack (terraform/):**

| Item | Qty | While running | While instance stopped |
|---|---|---|---|
| EC2 t3.medium | 1 | $0.0416/h | $0 |
| Public IPv4 | 1 | $0.0050/h | $0 (released on stop) |
| EBS gp3 root 30 GB + data 20 GB | 50 GB | $0.0055/h | $0.0055/h |
| Secrets Manager | 6 secrets | $0.0033/h | $0.0033/h |
| ECR + S3 | < 1 GB | ~$0.0002/h | ~$0.0002/h |
| **Total** | | **≈ $0.056/h (≈ $1.35/day 24 h)** | **≈ $0.009/h** |

Plan: ~2 working sessions × ~5 h up + idle stopped time until destroy ≈ $0.6–1.5 total, far below $50.

| Date (UTC) | Start | Stop | What was running | Hours | Est. cost | Running total |
|---|---|---|---|---|---|---|
| 2026-12-13 | — | — | local only (Docker Compose); no AWS resources yet | 0 | $0.00 | $0.00 |
| 2026-12-13 | — | — | lab counter at start of project: used $0.9 of $50 (evidence `00-cost-learner-lab-start.png`) | — | (lab) $0.90 | $0.90 |
| 2026-12-13 | 13:19 UTC | ≈ 22:50 UTC (lab session ended; the lab stops the instance) | terraform stack: t3.medium + 50 GB gp3 (30 GB root + 20 GB data volume) + 1 IPv4 + 6 secrets + ECR + S3; k3s Ready; image 0.1.0 in ECR (~99 MB compressed, ~$0.01/month storage); k8s manifests only dry-run (no extra cost). 15:5x UTC lab timer renewed (new end 19:50 UTC); the instance kept running, public IP unchanged 34.229.227.252. 16:25 UTC MySQL 8.4.6 StatefulSet deployed (5 Gi PVC on the existing data volume, no extra AWS cost). 16:47 UTC terraform apply: intra-VPC SG rule removed, main RT tagged ($0). 17:39–18:08 UTC app deployed, HPA load, image 0.1.1 pushed (ECR storage +≈ $0.01/month), rolling update and rollback; k6 ran on the laptop. 18:57 UTC lab timer renewed (new end ≈ 22:50 UTC), node kept running. 19:00–19:12 backup module files only (no AWS change); 19:18 UTC terraform apply: +1 Secrets Manager secret mysql-backup-password (≈ $0.013/day). 19:22–19:37 cluster step of the backup module (one 886 B object in S3, negligible cost). 20:08 UTC terraform apply -replace of the backup password (new secret version, no new resource, ≈ $0); 20:09–20:11 rotation in the cluster + 2nd backup object. 20:31 UTC monitoring stack in the cluster (Prometheus + exporters, 2Gi PVC on the existing data volume; no new AWS resource, $0 extra). 22:07 UTC Grafana in the cluster (no new AWS resource) | 9.5 | ≈ $0.51 | ≈ $1.41 (lab $0.90 + this session) |
| 2026-12-13/14 | ≈ 23:25 UTC | (running; checkpoint 01:45 UTC) | same stack after the lab restart (new public IP 54.166.148.83); ECR pull secret refreshed; 23:51 UTC Loki + Alloy in the cluster (2Gi PVC on the existing data volume, no new AWS resource, $0 extra); 00:42 UTC image 0.2.0 pushed to ECR (≈ 98 MB, ≈ +$0.01/month) and deployed; 00:58 UTC alert test (SIGTERM in one pod, in-cluster only); 01:27 UTC image 1.0.0 pushed to ECR (≈ 98 MB, ≈ +$0.01/month) and deployed | 2.3 | ≈ $0.13 | ≈ $1.54 |
