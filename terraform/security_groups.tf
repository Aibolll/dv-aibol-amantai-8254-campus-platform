# Firewall for the k3s node.
#   80/443   from 0.0.0.0/0   Traefik ingress (the only public entry point)
#   22       from var.ssh_allowed_cidr only (/32), rule absent when null -> SSM Session Manager
#   3306     NEVER (MySQL is ClusterIP inside k3s)
#   6443     NEVER public (kubectl runs on the node via SSM, or through an SSM port-forward)
#   VPC      no intra-VPC rule (single node)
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

# No intra-VPC ingress rule: single k3s node, pod-to-pod traffic stays on the node.
# (A rule "all from 10.148.0.0/16" would also open 3306 inside the VPC.)
# A second node would need only the k3s ports between nodes: 6443/tcp, 10250/tcp, 8472/udp
# (flannel VXLAN), source = this security group, never a CIDR and never 3306.

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.k3s_node.id
  description       = "Outbound: packages, ECR, S3, Secrets Manager, SSM"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  tags              = { Name = "${var.prefix}-sg-rule-egress" }
}
