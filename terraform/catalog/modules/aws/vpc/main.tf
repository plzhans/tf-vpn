locals {
  create = var.enabled && var.vpc_id == null ? toset(["this"]) : toset([])
  attach = var.enabled && var.vpc_id != null ? toset(["this"]) : toset([])
  # association 을 거쳐야 보조 대역 뒤에 서브넷이 생긴다
  vpc_id = var.vpc_id == null ? try(aws_vpc.this["this"].id, null) : try(aws_vpc_ipv4_cidr_block_association.this["this"].vpc_id, null)
  igw_id = var.vpc_id == null ? try(aws_internet_gateway.this["this"].id, null) : var.igw_id

  subnets = var.enabled ? var.public_subnets : {}
  public  = length(local.subnets) > 0 ? toset(["this"]) : toset([])

  flow_log                = var.enabled && var.flow_log.enabled ? toset(["this"]) : toset([])
  flow_log_role_name      = coalesce(var.flow_log.role_name, "${var.name}-flow-log-role")
  flow_log_log_group_name = coalesce(var.flow_log.log_group_name, "/aws/vpc/${var.name}/flow-log")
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

  tags = merge(var.tags, { Name = coalesce(var.default_security_group_name, var.name) })
}

resource "aws_internet_gateway" "this" {
  for_each = local.create

  vpc_id = aws_vpc.this[each.key].id

  tags = merge(var.tags, { Name = coalesce(var.igw_name, var.name) })
}

resource "aws_vpc_ipv4_cidr_block_association" "this" {
  for_each = local.attach

  vpc_id     = var.vpc_id
  cidr_block = var.cidr
}

resource "aws_subnet" "public" {
  for_each = local.subnets

  vpc_id                  = local.vpc_id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = each.value.map_public_ip_on_launch

  tags = merge(var.tags, { Name = coalesce(each.value.name, "${var.name}-public-${each.key}") })
}

resource "aws_route_table" "public" {
  for_each = local.public

  vpc_id = local.vpc_id

  tags = merge(var.tags, { Name = coalesce(var.public_route_table_name, var.name) })
}

resource "aws_route" "public_internet" {
  for_each = local.public

  route_table_id         = aws_route_table.public[each.key].id
  destination_cidr_block = var.public_route_cidr
  gateway_id             = local.igw_id
}

resource "aws_route_table_association" "public" {
  for_each = local.subnets

  subnet_id      = aws_subnet.public[each.key].id
  route_table_id = aws_route_table.public["this"].id
}

resource "aws_cloudwatch_log_group" "flow_log" {
  for_each = local.flow_log

  name              = local.flow_log_log_group_name
  retention_in_days = var.flow_log.retention_days
  kms_key_id        = var.flow_log.kms_key_arn

  tags = var.tags
}

resource "aws_iam_role" "flow_log" {
  for_each = local.flow_log

  name        = local.flow_log_role_name
  description = "VPC Flow Logs ${var.name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "vpc-flow-logs.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = var.tags
}

# CreateLogGroup 은 뺀다: 끈 뒤 늦게 온 로그가 보관 기한 없는 그룹을 다시 만든다
resource "aws_iam_role_policy" "flow_log" {
  for_each = local.flow_log

  name = var.flow_log.policy_name
  role = aws_iam_role.flow_log[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogGroups", "logs:DescribeLogStreams"]
      Resource = "${aws_cloudwatch_log_group.flow_log[each.key].arn}:*"
    }]
  })
}

resource "aws_flow_log" "this" {
  for_each = local.flow_log

  vpc_id                   = local.vpc_id
  traffic_type             = var.flow_log.traffic_type
  max_aggregation_interval = var.flow_log.max_aggregation_interval
  log_destination          = aws_cloudwatch_log_group.flow_log[each.key].arn
  iam_role_arn             = aws_iam_role.flow_log[each.key].arn

  tags = merge(var.tags, { Name = coalesce(var.flow_log.name, "${var.name}-flow-log") })

  depends_on = [aws_iam_role_policy.flow_log]
}
