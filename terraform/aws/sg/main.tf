module "security_group" {
  source   = "../../modules/aws/security-group"
  for_each = var.security_groups

  name          = each.value.name
  description   = each.value.description
  vpc_id        = each.value.vpc_id
  ingress_rules = each.value.ingress_rules
  egress_rules  = each.value.egress_rules
  tags          = each.value.tags
}
