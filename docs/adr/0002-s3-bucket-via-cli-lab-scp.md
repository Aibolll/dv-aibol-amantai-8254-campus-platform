# ADR 0002: S3 backup bucket created through the AWS CLI (terraform_data), not aws_s3_bucket

- Status: accepted
- Date: 2026-12-13
- Variant: dv-aibol-amantai-8254 (backup_retention_days = 30)

## Context
The first `terraform apply` created the bucket `dv-aibol-amantai-8254-backups-633116844163`, but the
`aws_s3_bucket` resource then failed (evidence `18-iac-terraform-apply.txt`):

```
AccessDenied: ... is not authorized to perform: s3:GetBucketObjectLockConfiguration ...
with an explicit deny in a service control policy
```

The AWS provider (6.x) reads the Object Lock configuration of every bucket on create **and on every
refresh**. The Learner Lab organization SCP explicitly denies this action, so `aws_s3_bucket`
can never be created or refreshed in this account. It cannot be fixed from inside the lab (no IAM /
SCP changes). Every other S3 API needed by the bucket settings is allowed (checked with the CLI:
versioning, encryption, public access block, ownership, lifecycle, policy, tagging).

## Decision
- The **bucket itself** is created by `terraform_data.backups_bucket` with a `local-exec`
  provisioner that runs `terraform/scripts/s3_bucket.ps1 -Action create` (AWS CLI):
  idempotent (an existing bucket is taken under management, nothing is deleted) and it sets the tags.
- A **destroy-time provisioner** runs `s3_bucket.ps1 -Action delete`: deletes every object version
  and delete marker, then the bucket, so `terraform destroy` → `apply` (reproducibility proof) works.
  Bucket name, region and the PowerShell executable are stored in `terraform_data.input`, because a
  destroy provisioner may not read variables.
- The script is **PowerShell**, not bash: on Windows `bash` in PATH can be WSL, not Git Bash.
  `var.local_exec_powershell` = `PowerShell` (Windows 5.1) or `pwsh` (Linux runner, PowerShell 7).
  JSON for the CLI is passed through a temp file (`file://`) to avoid quoting differences.
- All **settings stay normal Terraform resources** bound to the bucket name from `terraform_data`
  (with `depends_on`): `aws_s3_bucket_versioning`, `_server_side_encryption_configuration`,
  `_public_access_block`, `_ownership_controls`, `_lifecycle_configuration` (expiration and
  noncurrent expiration **30 days**), `aws_s3_bucket_policy` (TLS only). None of them reads Object Lock.
- The tainted `aws_s3_bucket.backups` was removed from state with `terraform state rm` (state only;
  the bucket was empty: 0 versions, 0 delete markers) and taken over by `terraform_data`.

## Alternatives considered
| Option | Why not |
|---|---|
| keep `aws_s3_bucket` | fails on every refresh because of the SCP |
| older AWS provider | also reads Object Lock; would downgrade every other resource |
| create the bucket by hand in the console | not reproducible, not IaC |
| `awscc` (Cloud Control) provider | uses the same caller credentials, same SCP deny; adds a second provider |

## Consequences
- (+) `terraform plan` is clean ("No changes"), lifecycle/versioning/encryption are still drift-checked by Terraform.
- (−) Terraform does not detect drift of the bucket's existence or tags (only of its settings).
- (−) `local-exec` needs the AWS CLI and PowerShell on the machine running Terraform.
- In a normal AWS account this ADR would be reverted to a plain `aws_s3_bucket`.
