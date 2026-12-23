locals {
  rules = { for r in flatten([
    for k, sg in var.security_groups : [
      for dir, list in { ingress = sg.ingress_rules, egress = sg.egress_rules } : [
        for rule in list : merge(rule, {
          key       = "${k}/${dir}/${rule.ip_protocol}-${coalesce(rule.from_port, "all")}-${coalesce(rule.to_port, "all")}-${rule.cidr_ipv4}"
          group     = k
          direction = dir
        })
      ]
    ]
  ]) : r.key => r }
}

resource "aws_security_group" "this" {
  for_each = var.security_groups

  name        = each.value.name
  description = each.value.description
  vpc_id      = each.value.vpc_id

  tags = merge(var.tags, each.value.tags, { Name = each.value.name })
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = { for k, r in local.rules : k => r if r.direction == "ingress" }

  security_group_id = aws_security_group.this[each.value.group].id
  description       = each.value.description
  ip_protocol       = each.value.ip_protocol
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = each.value.cidr_ipv4

  tags = merge(var.tags, var.security_groups[each.value.group].tags, each.value.name == null ? {} : { Name = each.value.name })
}

resource "aws_vpc_security_group_egress_rule" "this" {
  for_each = { for k, r in local.rules : k => r if r.direction == "egress" }

  security_group_id = aws_security_group.this[each.value.group].id
  description       = each.value.description
  ip_protocol       = each.value.ip_protocol
  from_port         = each.value.from_port
  to_port           = each.value.to_port
  cidr_ipv4         = each.value.cidr_ipv4

  tags = merge(var.tags, var.security_groups[each.value.group].tags, each.value.name == null ? {} : { Name = each.value.name })
}
