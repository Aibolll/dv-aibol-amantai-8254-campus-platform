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

| Date (UTC) | Start | Stop | What was running | Hours | Est. cost | Running total |
|---|---|---|---|---|---|---|
| 2026-12-13 | — | — | local only (Docker Compose); no AWS resources yet | 0 | $0.00 | $0.00 |
