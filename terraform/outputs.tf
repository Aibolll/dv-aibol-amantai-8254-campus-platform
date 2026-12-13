# No output contains a secret value. Secret NAMES/ARNs only.

output "vpc_id" {
  description = "VPC 10.148.0.0/16"
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "Public subnet (k3s node)"
  value       = aws_subnet.public.id
}

output "private_subnet_id" {
  description = "Private subnet (no internet route)"
  value       = aws_subnet.private.id
}

output "security_group_id" {
  description = "k3s node security group"
  value       = aws_security_group.k3s_node.id
}

output "instance_id" {
  description = "k3s server EC2 instance id (use with SSM Session Manager)"
  value       = aws_instance.k3s.id
}

output "instance_private_ip" {
  description = "Private IP (stable across stop/start)"
  value       = aws_instance.k3s.private_ip
}

output "instance_public_ip" {
  description = "Public IP at apply time. CHANGES after every lab stop/start: re-read with `aws ec2 describe-instances`."
  value       = aws_instance.k3s.public_ip
}

output "app_url" {
  description = "App URL via Traefik ingress (nip.io maps the IP to a hostname)"
  value       = "http://${replace(aws_instance.k3s.public_ip, ".", "-")}.nip.io"
}

output "ssm_connect_command" {
  description = "Shell on the node without SSH"
  value       = "aws ssm start-session --target ${aws_instance.k3s.id} --region ${var.region}"
}

output "ecr_repository_url" {
  description = "ECR repository for the app image (tags: git SHA + semver)"
  value       = aws_ecr_repository.app.repository_url
}

output "backup_bucket" {
  description = "S3 bucket for MySQL backups (lifecycle 30 days)"
  value       = terraform_data.backups_bucket.output.bucket
}

output "secret_names" {
  description = "Secrets Manager secret names (values are never output)"
  value       = [for s in aws_secretsmanager_secret.secret : s.name]
}

output "data_volume_id" {
  description = "EBS volume with PVC data (MySQL etc.)"
  value       = aws_ebs_volume.data.id
}
