# Single k3s server node (cluster = k3s-1-node).
# Identity: existing LabInstanceProfile (LabRole). No access keys on the VM.
# Bootstrap: user-data installs k3s (systemd, enabled at boot), awscli, mounts the data volume.
# User-data contains NO secrets.

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical (alias "amazon"; same AMI as SSM /aws/service/canonical/ubuntu/server/24.04/...)

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_iam_instance_profile" "lab" {
  name = var.instance_profile_name
}

# Separate EBS volume for PVC data (MySQL, Prometheus, Loki): survives instance replacement.
resource "aws_ebs_volume" "data" {
  availability_zone = var.availability_zone
  size              = var.data_volume_size_gb
  type              = "gp3"
  encrypted         = true

  tags = { Name = "${var.prefix}-ebs-k3s-data" }
}

resource "aws_instance" "k3s" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.k3s_node.id]
  associate_public_ip_address = true
  iam_instance_profile        = data.aws_iam_instance_profile.lab.name
  key_name                    = var.key_name

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    prefix         = var.prefix
    k3s_version    = var.k3s_version
    region         = var.region
    data_volume_id = aws_ebs_volume.data.id
  })
  user_data_replace_on_change = true

  # IMDSv2 only; hop limit 2 so pods (ECR token refresher) can get LabRole credentials.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size_gb
    encrypted             = true
    delete_on_termination = true
    tags                  = { Name = "${var.prefix}-ebs-k3s-root" }
  }

  credit_specification {
    cpu_credits = "standard" # avoid "unlimited" surprise charges on t3
  }

  tags = { Name = "${var.prefix}-k3s-server" }

  lifecycle {
    ignore_changes = [ami] # do not replace the node when Canonical publishes a newer AMI
  }
}

resource "aws_volume_attachment" "data" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.data.id
  instance_id = aws_instance.k3s.id
}
