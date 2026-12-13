data "aws_caller_identity" "current" {}

# --- ECR: app image, tags = git SHA + semver, never overwritten (IMMUTABLE) ---
resource "aws_ecr_repository" "app" {
  name                 = "${var.prefix}-app"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true # allows terraform destroy / re-apply proof

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = { Name = "${var.prefix}-app" }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "keep the last 30 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 30
      }
      action = { type = "expire" }
    }]
  })
}

# --- S3: MySQL backups. Versioning, encryption, no public access, TLS only, 30-day lifecycle ---
# The bucket itself is created by the AWS CLI (scripts/s3_bucket.ps1), NOT by aws_s3_bucket:
# the provider reads s3:GetBucketObjectLockConfiguration on every refresh and the Learner Lab
# SCP explicitly denies it (ADR 0002). Every setting of the bucket below is a normal resource.
locals {
  backup_bucket_name = "${var.prefix}-backups-${data.aws_caller_identity.current.account_id}"
}

resource "terraform_data" "backups_bucket" {
  # everything the destroy-time provisioner needs is stored here (it cannot read variables)
  input = {
    bucket = local.backup_bucket_name
    region = var.region
    prefix = var.prefix
    shell  = var.local_exec_powershell
  }
  triggers_replace = [local.backup_bucket_name, var.region]

  provisioner "local-exec" {
    interpreter = [self.input.shell, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command"]
    command     = "& '${path.module}/scripts/s3_bucket.ps1' -Action create -Bucket '${self.input.bucket}' -Region '${self.input.region}' -Prefix '${self.input.prefix}'; exit $LASTEXITCODE"
  }

  # empties every object version + delete marker, then deletes the bucket (destroy -> re-apply proof)
  provisioner "local-exec" {
    when        = destroy
    interpreter = [self.input.shell, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command"]
    command     = "& '${path.module}/scripts/s3_bucket.ps1' -Action delete -Bucket '${self.input.bucket}' -Region '${self.input.region}'; exit $LASTEXITCODE"
  }
}

resource "aws_s3_bucket_versioning" "backups" {
  bucket = terraform_data.backups_bucket.output.bucket
  versioning_configuration {
    status = "Enabled"
  }
  depends_on = [terraform_data.backups_bucket]
}

resource "aws_s3_bucket_server_side_encryption_configuration" "backups" {
  bucket = terraform_data.backups_bucket.output.bucket
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
  depends_on = [terraform_data.backups_bucket]
}

resource "aws_s3_bucket_public_access_block" "backups" {
  bucket                  = terraform_data.backups_bucket.output.bucket
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
  depends_on              = [terraform_data.backups_bucket]
}

resource "aws_s3_bucket_ownership_controls" "backups" {
  bucket = terraform_data.backups_bucket.output.bucket
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
  depends_on = [terraform_data.backups_bucket]
}

resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = terraform_data.backups_bucket.output.bucket

  rule {
    id     = "${var.prefix}-expire-backups-${var.backup_retention_days}d"
    status = "Enabled"
    filter {
      prefix = "" # whole bucket: every backup expires after backup_retention_days
    }
    expiration {
      days = var.backup_retention_days
    }
    noncurrent_version_expiration {
      noncurrent_days = var.backup_retention_days
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  depends_on = [terraform_data.backups_bucket, aws_s3_bucket_versioning.backups]
}

resource "aws_s3_bucket_policy" "backups_tls_only" {
  bucket = terraform_data.backups_bucket.output.bucket
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = ["arn:aws:s3:::${terraform_data.backups_bucket.output.bucket}", "arn:aws:s3:::${terraform_data.backups_bucket.output.bucket}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })

  depends_on = [terraform_data.backups_bucket, aws_s3_bucket_public_access_block.backups]
}
