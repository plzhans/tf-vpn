locals {
  # 규칙 key = 프로토콜-포트-대역 (예: udp-51820-51820-0.0.0.0/0)
  ingress = { for r in var.ingress_rules : "${r.ip_protocol}-${coalesce(r.from_port, "all")}-${coalesce(r.to_port, "all")}-${r.cidr_ipv4}" => r }
  egress  = { for r in var.egress_rules : "${r.ip_protocol}-${coalesce(r.from_port, "all")}-${coalesce(r.to_port, "all")}-${r.cidr_ipv4}" => r }
}

resource "aws_security_group" "this" {
  name        = var.name
  description = var.description
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = var.name })
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = local.ingress

  security_group_id = aws_security_group.this.id
  description       = each.value.description
  ip_protocol       = each.value.ip_protocol
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = each.value.cidr_ipv4

  tags = var.tags
}

resource "aws_vpc_security_group_egress_rule" "this" {
  for_each = local.egress

  security_group_id = aws_security_group.this.id
  description       = each.value.description
  ip_protocol       = each.value.ip_protocol
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = each.value.cidr_ipv4

  tags = var.tags
}
