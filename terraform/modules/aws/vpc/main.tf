resource "aws_vpc" "this" {
  for_each = var.vpcs

  cidr_block           = each.value.cidr
  enable_dns_support   = each.value.enable_dns_support
  enable_dns_hostnames = each.value.enable_dns_hostnames

  tags = merge(var.tags, each.value.tags, { Name = each.value.name })
}

# VPC 기본 SG 는 규칙을 모두 비워 사용하지 못하게 한다
resource "aws_default_security_group" "this" {
  for_each = { for k, v in var.vpcs : k => v if v.manage_default_security_group }

  vpc_id = aws_vpc.this[each.key].id

  tags = merge(var.tags, each.value.tags, { Name = "${each.value.name}-default-sg-unused" })
}
