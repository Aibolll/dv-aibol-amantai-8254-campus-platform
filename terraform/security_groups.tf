# Firewall for the k3s node.
#   80/443   from 0.0.0.0/0   Traefik ingress (the only public entry point)
#   22       from var.ssh_allowed_cidr only (/32), rule absent when null -> SSM Session Manager
#   3306     NEVER (MySQL is ClusterIP inside k3s)
#   6443     NEVER public (kubectl runs on the node via SSM, or through an SSM port-forward)
#   egress   all: OS/k3s packages, ECR image pulls, S3 backups, Secrets Manager, SSM (no NAT/VPC endpoints)

resource "aws_security_group" "k3s_node" {
  name        = "${var.prefix}-sg-k3s-node"
  description = "k3s node: only HTTP/HTTPS public, SSH only from one IP if set, no MySQL"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.prefix}-sg-k3s-node" }
}

resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.k3s_node.id
  description       = "HTTP to Traefik ingress"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
  tags              = { Name = "${var.prefix}-sg-rule-http" }
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.k3s_node.id
  description       = "HTTPS to Traefik ingress"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
  tags              = { Name = "${var.prefix}-sg-rule-https" }
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  count             = var.ssh_allowed_cidr == null ? 0 : 1
  security_group_id = aws_security_group.k3s_node.id
  description       = "SSH from the student's IP only"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = var.ssh_allowed_cidr
  tags              = { Name = "${var.prefix}-sg-rule-ssh" }
}

resource "aws_vpc_security_group_ingress_rule" "intra_vpc" {
  security_group_id = aws_security_group.k3s_node.id
  description       = "Node-to-node traffic inside the VPC (future second k3s node)"
  ip_protocol       = "-1"
  cidr_ipv4         = var.vpc_cidr
  tags              = { Name = "${var.prefix}-sg-rule-intra-vpc" }
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.k3s_node.id
  description       = "Outbound: packages, ECR, S3, Secrets Manager, SSM"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  tags              = { Name = "${var.prefix}-sg-rule-egress" }
}
