variable "region" {
  description = "AWS region. Learner Lab allows us-east-1 only."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = var.region == "us-east-1"
    error_message = "Learner Lab: only us-east-1 is allowed."
  }
}

variable "prefix" {
  description = "Variant resource prefix, the start of every resource name."
  type        = string
  default     = "dv-aibol-amantai-8254"
}

variable "vpc_cidr" {
  description = "Variant VPC CIDR."
  type        = string
  default     = "10.148.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Public subnet (k3s node, Traefik ingress on 80/443)."
  type        = string
  default     = "10.148.1.0/24"
}

variable "private_subnet_cidr" {
  description = "Private subnet (no route to the internet). Reserved for future nodes/DB; see ADR 0001."
  type        = string
  default     = "10.148.2.0/24"
}

variable "availability_zone" {
  description = "AZ for the single k3s node, its data volume and both subnets."
  type        = string
  default     = "us-east-1a"
}

variable "instance_type" {
  description = "k3s server size. t3.medium (2 vCPU, 4 GiB) fits k3s + MySQL + Prometheus/Grafana/Loki."
  type        = string
  default     = "t3.medium"

  validation {
    condition     = can(regex("^[a-z0-9]+\\.(nano|micro|small|medium|large)$", var.instance_type))
    error_message = "Learner Lab: only nano, micro, small, medium or large instance types."
  }
}

variable "root_volume_size_gb" {
  description = "Root EBS volume (OS, k3s, container images)."
  type        = number
  default     = 30
}

variable "data_volume_size_gb" {
  description = "Separate EBS volume for k3s local-path PVCs (MySQL data, Prometheus, Loki). Survives instance replacement."
  type        = number
  default     = 20

  validation {
    condition     = var.data_volume_size_gb + var.root_volume_size_gb <= 100
    error_message = "Learner Lab: keep total EBS <= 100 GB."
  }
}

variable "k3s_version" {
  description = "Pinned k3s version (reproducible installs)."
  type        = string
  default     = "v1.36.7+k3s1"
}

variable "ssh_allowed_cidr" {
  description = "Optional: your public IP as x.x.x.x/32 to allow SSH. null = no SSH rule at all (use SSM Session Manager). Never 0.0.0.0/0."
  type        = string
  default     = null

  validation {
    condition     = var.ssh_allowed_cidr == null || (can(cidrhost(var.ssh_allowed_cidr, 0)) && endswith(coalesce(var.ssh_allowed_cidr, "x"), "/32"))
    error_message = "ssh_allowed_cidr must be a single IP as x.x.x.x/32 (never 0.0.0.0/0)."
  }
}

variable "key_name" {
  description = "Optional existing EC2 key pair name for SSH (e.g. vockey). null = no key, SSM only."
  type        = string
  default     = null
}

variable "instance_profile_name" {
  description = "Existing Learner Lab instance profile (IAM cannot be created in the lab)."
  type        = string
  default     = "LabInstanceProfile"
}

variable "local_exec_powershell" {
  description = "PowerShell executable for local-exec (S3 bucket create/delete): \"PowerShell\" on Windows, \"pwsh\" on Linux/macOS. Never relies on bash from PATH."
  type        = string
  default     = "PowerShell"

  validation {
    condition     = contains(["PowerShell", "pwsh"], var.local_exec_powershell)
    error_message = "local_exec_powershell must be \"PowerShell\" (Windows) or \"pwsh\" (Linux/macOS)."
  }
}

variable "backup_retention_days" {
  description = "Variant: S3 lifecycle expiration for MySQL backups."
  type        = number
  default     = 30
}

variable "secret_names" {
  description = "Secrets Manager entries (suffixes) created with a generated value. Rotation/changes happen outside Terraform."
  type        = list(string)
  default = [
    "mysql-root-password",
    "mysql-admin-password",
    "mysql-app-rw-password",
    "mysql-app-ro-password",
    "mysql-backup-password",
    "app-secret-key",
    "grafana-admin-password",
  ]
}
