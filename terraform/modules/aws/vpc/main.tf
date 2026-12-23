locals {
  create = var.vpc_id == null ? toset(["this"]) : toset([])
  attach = var.vpc_id == null ? toset([]) : toset(["this"])

  # association 을 거쳐야 보조 대역 뒤에 서브넷이 생긴다
  vpc_id = var.vpc_id == null ? aws_vpc.this["this"].id : aws_vpc_ipv4_cidr_block_association.this["this"].vpc_id
  igw_id = var.vpc_id == null ? aws_internet_gateway.this["this"].id : var.igw_id

  public = length(var.public_subnets) > 0 ? toset(["this"]) : toset([])
}

resource "aws_vpc" "this" {
  for_each = local.create

  cidr_block           = var.cidr
  enable_dns_support   = var.enable_dns_support
  enable_dns_hostnames = var.enable_dns_hostnames

  tags = merge(var.tags, { Name = var.name })
}

# 규칙 없이 두면 기본 SG 의 전체 허용이 지워진다
resource "aws_default_security_group" "this" {
  for_each = var.manage_default_security_group ? local.create : toset([])

  vpc_id = aws_vpc.this[each.key].id

  tags = merge(var.tags, { Name = coalesce(var.default_security_group_name, "${var.name}-default-sg-unused") })
}

resource "aws_internet_gateway" "this" {
  for_each = local.create

  vpc_id = aws_vpc.this[each.key].id

  tags = merge(var.tags, { Name = coalesce(var.igw_name, "${var.name}-IGW") })
}

resource "aws_vpc_ipv4_cidr_block_association" "this" {
  for_each = local.attach

  vpc_id     = var.vpc_id
  cidr_block = var.cidr
}

resource "aws_subnet" "public" {
  for_each = var.public_subnets

  vpc_id                  = local.vpc_id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = each.value.map_public_ip_on_launch

  tags = merge(var.tags, { Name = each.value.name })
}

resource "aws_route_table" "public" {
  for_each = local.public

  vpc_id = local.vpc_id

  tags = merge(var.tags, { Name = coalesce(var.public_route_table_name, "${var.name}-RTB-PUBLIC") })
}

resource "aws_route" "public_internet" {
  for_each = local.public

  route_table_id         = aws_route_table.public[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = local.igw_id
}

resource "aws_route_table_association" "public" {
  for_each = var.public_subnets

  subnet_id      = aws_subnet.public[each.key].id
  route_table_id = aws_route_table.public["this"].id
}
