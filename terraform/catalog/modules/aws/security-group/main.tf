locals {
  count = var.enabled ? 1 : 0
}

resource "aws_security_group" "this" {
  count = local.count

  name        = var.name
  description = var.description
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = var.name })
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = var.enabled ? var.ingress_rules : {}

  security_group_id = aws_security_group.this[0].id
  description       = each.value.description
  ip_protocol       = each.value.ip_protocol
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = each.value.cidr_ipv4
  cidr_ipv6         = each.value.cidr_ipv6

  tags = merge(var.tags, { Name = coalesce(each.value.name, "${var.name}-${each.key}") })
}

resource "aws_vpc_security_group_egress_rule" "this" {
  for_each = var.enabled ? var.egress_rules : {}

  security_group_id = aws_security_group.this[0].id
  description       = each.value.description
  ip_protocol       = each.value.ip_protocol
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = each.value.cidr_ipv4
  cidr_ipv6         = each.value.cidr_ipv6

  tags = merge(var.tags, { Name = coalesce(each.value.name, "${var.name}-${each.key}") })
}
