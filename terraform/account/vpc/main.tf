module "vpc" {
  source   = "../../../../../modules/aws/vpc"
  for_each = var.vpcs

  name                        = each.value.name
  cidr                        = each.value.cidr
  igw_name                    = each.value.igw_name
  public_route_table_name     = each.value.public_route_table_name
  default_security_group_name = each.value.default_security_group_name
  public_subnets              = each.value.public_subnets
}
