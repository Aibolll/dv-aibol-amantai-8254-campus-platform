# State is LOCAL (terraform.tfstate, gitignored). Reason: the Learner Lab account and its
# credentials are temporary; an S3 backend would be lost together with the lab anyway.
# See docs/adr and REPORT.md section 13.
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# Credentials come ONLY from environment variables (AWS_ACCESS_KEY_ID,
# AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN) copied from Learner Lab "AWS Details".
# They are never written to any file.
provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.prefix
      Theme     = "career-fair-booths"
      ManagedBy = "terraform"
      Owner     = "aibol-amantai"
    }
  }
}
