variable "name" { type = string }
variable "vpc_cidr" { type = string }
variable "az" { type = string }
variable "client_cidr" { type = string }

resource "aws_vpc" "lab" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.name}-vpc" }
}
resource "aws_subnet" "web" {
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 1)
  availability_zone       = var.az
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.name}-web" }
}
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "${var.name}-igw" }
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = { Name = "${var.name}-public" }
}
resource "aws_route_table_association" "web" {
  subnet_id      = aws_subnet.web.id
  route_table_id = aws_route_table.public.id
}
resource "aws_security_group" "web" {
  name        = "${var.name}-web"
  description = "Shipcheck HTTP demo from one IPv4 address"
  vpc_id      = aws_vpc.lab.id
  ingress {
    description = "Reviewer only"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.client_cidr]
  }
  # Ubuntu package mirrors use HTTP. Snap, ECR and Systems Manager use HTTPS.
  dynamic "egress" {
    for_each = [80, 443]
    content {
      description = "Bootstrap and service endpoints TCP ${egress.value}"
      from_port   = egress.value
      to_port     = egress.value
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }
  tags = { Name = "${var.name}-web" }
}
output "vpc_id" { value = aws_vpc.lab.id }
output "subnet_id" {
  value      = aws_subnet.web.id
  depends_on = [aws_route_table_association.web]
}
output "security_group_id" { value = aws_security_group.web.id }
