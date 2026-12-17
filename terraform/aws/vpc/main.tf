module "vpc" {
  source   = "../../modules/aws/vpc"
  for_each = var.vpcs

  name                          = each.value.name
  cidr                          = each.value.cidr
  enable_dns_support            = each.value.enable_dns_support
  enable_dns_hostnames          = each.value.enable_dns_hostnames
  manage_default_security_group = each.value.manage_default_security_group
  tags                          = each.value.tags
}
