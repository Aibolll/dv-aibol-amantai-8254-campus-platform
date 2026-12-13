# Terraform — dv-aibol-amantai-8254 (Career Fair Booths)

Creates the whole AWS side of the project in **us-east-1** (AWS Academy Learner Lab).
Every resource name / `Name` tag starts with `dv-aibol-amantai-8254`.

| File | Creates |
|---|---|
| `network.tf` | VPC `10.148.0.0/16`, IGW, public subnet `10.148.1.0/24`, private subnet `10.148.2.0/24`, route tables, locked default SG |
| `security_groups.tf` | SG of the k3s node: 80/443 public, 22 only from `ssh_allowed_cidr` (/32, optional), intra-VPC, egress all. **No 3306, no 6443** |
| `compute.tf` | Ubuntu 24.04 EC2 `t3.medium` with `LabInstanceProfile`, IMDSv2, encrypted gp3 root, separate encrypted gp3 data volume for PVCs |
| `user_data.sh.tftpl` | bootstrap: awscli, SSM agent, data volume mount, k3s server (systemd, enabled at boot). **No secrets** |
| `registry_storage.tf` | ECR `dv-aibol-amantai-8254-app` (IMMUTABLE tags, scan on push, keep 30); S3 backup bucket via `terraform_data` + `scripts/s3_bucket.ps1` (AWS CLI, see ADR 0002) with versioning, AES256, public access block, ownership, TLS-only policy, lifecycle **30 days** as Terraform resources |
| `scripts/s3_bucket.ps1` | create (idempotent) / delete (all versions) the backup bucket; PowerShell 5.1 or 7 |
| `secrets.tf` | Secrets Manager `dv-aibol-amantai-8254/<name>` with generated values (`random_password`, 16+ chars, no symbol) |
| `outputs.tf` | ids, IPs, URLs, names. **No secret values** |

## Lab constraints honoured
- IAM: no `aws_iam_*` resources; the existing `LabInstanceProfile` is read with a data source.
- Instance type validated to nano/micro/small/medium/large; total EBS validated ≤ 100 GB.
- No NAT gateway, no load balancer, no Elastic IP (cost). One public IPv4.
- `aws_s3_bucket` is **not used**: the lab SCP denies `s3:GetBucketObjectLockConfiguration`, which the provider reads on every refresh (ADR 0002).
- State is **local** (`terraform.tfstate`, gitignored, contains generated secret values → never commit it).

## Variables

| Name | Default | Meaning |
|---|---|---|
| `region` | `us-east-1` | only us-east-1 allowed (validated) |
| `prefix` | `dv-aibol-amantai-8254` | variant prefix |
| `vpc_cidr` | `10.148.0.0/16` | variant VPC CIDR |
| `public_subnet_cidr` | `10.148.1.0/24` | public subnet |
| `private_subnet_cidr` | `10.148.2.0/24` | private subnet (no internet route) |
| `availability_zone` | `us-east-1a` | AZ for node, volume, subnets |
| `instance_type` | `t3.medium` | k3s server size |
| `root_volume_size_gb` | `30` | root EBS |
| `data_volume_size_gb` | `20` | PVC data EBS |
| `k3s_version` | `v1.36.7+k3s1` | pinned k3s |
| `ssh_allowed_cidr` | `null` | your IP `/32` to allow SSH; `null` = SSM only |
| `key_name` | `null` | EC2 key pair (e.g. `vockey`) if SSH is used |
| `instance_profile_name` | `LabInstanceProfile` | existing lab profile |
| `local_exec_powershell` | `PowerShell` | `PowerShell` on Windows, `pwsh` on Linux (local-exec for the S3 bucket) |
| `backup_retention_days` | `30` | variant S3 lifecycle |
| `secret_names` | 6 names | Secrets Manager entries |

## Usage
Requires: Terraform ≥ 1.6, AWS CLI v2, PowerShell (Windows) or `pwsh` (Linux: `-var local_exec_powershell=pwsh`).

```bash
# 1. copy AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY / AWS_SESSION_TOKEN from Learner Lab "AWS Details"
#    into env vars of this shell (never into a file)
cd terraform
terraform init
terraform plan -out tfplan
terraform apply tfplan          # ask before running: costs money
terraform output
terraform plan                  # must say "No changes"
terraform destroy               # at the end of the project
```

After every lab session start the instance gets a **new public IP**: `terraform apply -refresh-only` or
`aws ec2 describe-instances --filters Name=tag:Name,Values=dv-aibol-amantai-8254-k3s-server --query 'Reservations[].Instances[].PublicIpAddress'`.

## Accepted IaC-scan exceptions
See `/.trivyignore.yaml`: `AWS-0104` (egress all, no NAT/endpoints in the lab) and `AWS-0132` (SSE-S3 instead of CMK, IAM is fixed in the lab).
