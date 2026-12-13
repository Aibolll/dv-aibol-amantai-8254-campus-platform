# VPC 10.148.0.0/16 with one public and one private subnet.
# No NAT gateway (cost, ~$32/month + traffic): the private subnet has no internet route.
# The single k3s node lives in the public subnet; MySQL runs INSIDE the cluster
# (ClusterIP only) and port 3306 is never opened in any security group.

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.prefix}-vpc" }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.prefix}-igw" }
}

resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.public_subnet_cidr
  availability_zone = var.availability_zone
  # public IP is requested per instance (associate_public_ip_address), not for every ENI in the subnet
  map_public_ip_on_launch = false

  tags = { Name = "${var.prefix}-public-a", Tier = "public" }
}

resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.private_subnet_cidr
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false

  tags = { Name = "${var.prefix}-private-a", Tier = "private" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = { Name = "${var.prefix}-rt-public" }
}

# Private route table: only the implicit "local" route (10.148.0.0/16). No 0.0.0.0/0.
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.prefix}-rt-private" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

# Lock down the VPC default security group (no rules at all).
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.prefix}-default-sg-locked" }
}

# The main route table AWS creates with the VPC. Adopted only to give it a Name tag
# (every resource carries the prefix). Subnets use the explicit tables above, so this one
# is attached to nothing. No route blocks = Terraform leaves its routes (local only) as they are.
resource "aws_default_route_table" "main" {
  default_route_table_id = aws_vpc.main.default_route_table_id
  tags                   = { Name = "${var.prefix}-rt-main" }
}
