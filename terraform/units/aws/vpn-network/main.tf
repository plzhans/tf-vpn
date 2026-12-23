module "vpc" {
  source   = "../../../../../../../modules/aws/vpc"
  for_each = local.vpc

  name                        = each.value.name
  cidr                        = each.value.cidr
  vpc_id                      = each.value.vpc_id
  igw_id                      = each.value.igw_id
  igw_name                    = each.value.igw_name
  public_route_table_name     = each.value.public_route_table_name
  default_security_group_name = each.value.default_security_group_name
  public_subnets              = each.value.public_subnets
}

module "vpc_security_group" {
  source = "../../../../../../../modules/aws/vpc-security-group"

  security_groups = local.vpc_security_group
}
