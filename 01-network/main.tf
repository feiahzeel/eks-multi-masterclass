# ── VPC ───────────────────────────────────────────────────────────────────────
resource "aws_vpc" "main" {
  provider             = aws.dev
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.environment}-vpc-eks-migration" }
}

# ── Subnets públicas ──────────────────────────────────────────────────────────
resource "aws_subnet" "public_az_a" {
  provider                = aws.dev
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "${local.vpc_base}.1.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true
  tags = {
    Name                     = "${var.environment}-subnet-public-az-a"
    "kubernetes.io/role/elb" = "1"
  }
}

resource "aws_subnet" "public_az_b" {
  provider                = aws.dev
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "${local.vpc_base}.2.0/24"
  availability_zone       = "${var.aws_region}b"
  map_public_ip_on_launch = true
  tags = {
    Name                     = "${var.environment}-subnet-public-az-b"
    "kubernetes.io/role/elb" = "1"
  }
}

# ── Subnets privadas ──────────────────────────────────────────────────────────
resource "aws_subnet" "private_az_a" {
  provider          = aws.dev
  vpc_id            = aws_vpc.main.id
  cidr_block        = "${local.vpc_base}.10.0/24"
  availability_zone = "${var.aws_region}a"
  tags = {
    Name                              = "${var.environment}-subnet-private-az-a"
    "kubernetes.io/role/internal-elb" = "1"
    "kubernetes.io/cluster/${var.environment}-eks" = "shared"
  }
}

resource "aws_subnet" "private_az_b" {
  provider          = aws.dev
  vpc_id            = aws_vpc.main.id
  cidr_block        = "${local.vpc_base}.11.0/24"
  availability_zone = "${var.aws_region}b"
  tags = {
    Name                              = "${var.environment}-subnet-private-az-b"
    "kubernetes.io/role/internal-elb" = "1"
    "kubernetes.io/cluster/${var.environment}-eks" = "shared"
  }
}

# ── Internet Gateway ──────────────────────────────────────────────────────────
resource "aws_internet_gateway" "main" {
  provider = aws.dev
  vpc_id   = aws_vpc.main.id
  tags     = { Name = "${var.environment}-igw" }
}

# ── Route Tables ──────────────────────────────────────────────────────────────
resource "aws_route_table" "public" {
  provider = aws.dev
  vpc_id   = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
  tags = { Name = "${var.environment}-rt-public" }
}

resource "aws_route_table" "private" {
  provider = aws.dev
  vpc_id   = aws_vpc.main.id
  tags     = { Name = "${var.environment}-rt-private" }
}

# ── Asociaciones RT ───────────────────────────────────────────────────────────
resource "aws_route_table_association" "public_az_a" {
  provider       = aws.dev
  subnet_id      = aws_subnet.public_az_a.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "public_az_b" {
  provider       = aws.dev
  subnet_id      = aws_subnet.public_az_b.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private_az_a" {
  provider       = aws.dev
  subnet_id      = aws_subnet.private_az_a.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "private_az_b" {
  provider       = aws.dev
  subnet_id      = aws_subnet.private_az_b.id
  route_table_id = aws_route_table.private.id
}

# ── Transit Gateway Attachment ────────────────────────────────────────────────
resource "aws_ec2_transit_gateway_vpc_attachment" "main" {
  provider           = aws.dev
  transit_gateway_id = var.tgw_id
  vpc_id             = aws_vpc.main.id
  subnet_ids         = [aws_subnet.private_az_a.id, aws_subnet.private_az_b.id]
  tags               = { Name = "${var.environment}-tgw-attachment" }
}

resource "aws_ec2_transit_gateway_vpc_attachment_accepter" "main" {
  provider                      = aws.networking
  transit_gateway_attachment_id = aws_ec2_transit_gateway_vpc_attachment.main.id
  tags                          = { Name = "${var.environment}-tgw-accepter" }
}

resource "aws_route" "private_to_tgw" {
  provider               = aws.dev
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  transit_gateway_id     = aws_ec2_transit_gateway_vpc_attachment.main.transit_gateway_id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment_accepter.main]
}
