# =============================================================================
# Module: Networking (2-AZ VPC, Subnets, NAT, Route Tables, Security Groups)
# =============================================================================
# Architecture:
# - 2 Public Subnets (AZ a, AZ b): host ALB and NAT Gateway(s).
# - 2 Private Subnets (AZ a, AZ b): host ECS Fargate tasks and RDS PostgreSQL.
# - Security groups chain strictly by SG reference — 0.0.0.0/0 is allowed ONLY
#   on the ALB HTTP listener (port 80).
# =============================================================================

variable "name_prefix" { type = string }
variable "vpc_cidr" { type = string }
variable "container_port" { type = number }
variable "single_nat_gateway" { type = bool }

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true # Required for RDS DNS endpoint resolution
  enable_dns_hostnames = true # Required for private DNS names & VPC endpoints

  tags = {
    Name = "${var.name_prefix}-vpc"
  }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${var.name_prefix}-igw"
  }
}

# 2 Public Subnets — cidrsubnet carves /24s cleanly from a /16 VPC CIDR
resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.this.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true # Needed only for public subnet resources (e.g., NAT/ALB)

  tags = {
    Name = "${var.name_prefix}-public-${local.azs[count.index]}"
    Tier = "public"
  }
}

# 2 Private Subnets — ECS tasks and RDS live here with NO public IP addresses
resource "aws_subnet" "private" {
  count                   = 2
  vpc_id                  = aws_vpc.this.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index + 10)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-private-${local.azs[count.index]}"
    Tier = "private"
  }
}

# Public route table: sends outbound internet traffic through the Internet Gateway
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = {
    Name = "${var.name_prefix}-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# NAT Gateway EIP(s) + NAT Gateway(s)
# Setting single_nat_gateway = true saves ~$32/mo in dev/demo; false deploys 1 per AZ for HA.
locals {
  nat_count = var.single_nat_gateway ? 1 : 2
}

resource "aws_eip" "nat" {
  count  = local.nat_count
  domain = "vpc"

  tags = {
    Name = "${var.name_prefix}-nat-eip-${count.index}"
  }
}

resource "aws_nat_gateway" "this" {
  count         = local.nat_count
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  depends_on    = [aws_internet_gateway.this]

  tags = {
    Name = "${var.name_prefix}-nat-${count.index}"
  }
}

# Private route tables: ECS tasks pull ECR images & call Secrets Manager/SSM/S3 via NAT
resource "aws_route_table" "private" {
  count  = 2
  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this[var.single_nat_gateway ? 0 : count.index].id
  }

  tags = {
    Name = "${var.name_prefix}-private-rt-${local.azs[count.index]}"
  }
}

resource "aws_route_table_association" "private" {
  count          = 2
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

# -----------------------------------------------------------------------------
# Security Groups (Least-privilege SG-to-SG chaining)
# -----------------------------------------------------------------------------

# 1. ALB Security Group — ONLY resource allowed ingress from 0.0.0.0/0 (HTTP port 80)
resource "aws_security_group" "alb" {
  name        = "${var.name_prefix}-alb-sg"
  description = "Allows public HTTP traffic (from CloudFront/clients) to the ALB."
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "HTTP from internet (CloudFront origin traffic)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Egress strictly limited to the ECS container port inside the VPC
  egress {
    description = "Forward only to VPC container port"
    from_port   = var.container_port
    to_port     = var.container_port
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = {
    Name = "${var.name_prefix}-alb-sg"
  }
}

# 2. ECS Task Security Group — accepts traffic ONLY from the ALB Security Group
resource "aws_security_group" "ecs" {
  name        = "${var.name_prefix}-ecs-sg"
  description = "Allows inbound API traffic only from the ALB security group."
  vpc_id      = aws_vpc.this.id

  ingress {
    description     = "App traffic strictly from ALB SG"
    from_port       = var.container_port
    to_port         = var.container_port
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # Outbound HTTPS (443) for ECR, CloudWatch Logs, Secrets Manager, SSM, and S3
  egress {
    description = "HTTPS to AWS APIs via NAT Gateway"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Outbound PostgreSQL (5432) strictly inside VPC CIDR
  egress {
    description = "PostgreSQL to private RDS"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = {
    Name = "${var.name_prefix}-ecs-sg"
  }
}

# 3. RDS Security Group — accepts PostgreSQL traffic ONLY from the ECS Security Group
resource "aws_security_group" "rds" {
  name        = "${var.name_prefix}-rds-sg"
  description = "Allows PostgreSQL connections strictly from the ECS task security group."
  vpc_id      = aws_vpc.this.id

  ingress {
    description     = "PostgreSQL strictly from ECS tasks SG"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.ecs.id]
  }

  # RDS never needs outbound internet access
  tags = {
    Name = "${var.name_prefix}-rds-sg"
  }
}

output "vpc_id" { value = aws_vpc.this.id }
output "public_subnet_ids" { value = aws_subnet.public[*].id }
output "private_subnet_ids" { value = aws_subnet.private[*].id }
output "alb_sg_id" { value = aws_security_group.alb.id }
output "ecs_sg_id" { value = aws_security_group.ecs.id }
output "rds_sg_id" { value = aws_security_group.rds.id }
