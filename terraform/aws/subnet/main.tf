module "subnet" {
  source   = "../../modules/aws/subnet"
  for_each = var.subnets

  name                    = each.value.name
  vpc_id                  = each.value.vpc_id
  cidr                    = each.value.cidr
  az                      = each.value.az
  map_public_ip_on_launch = each.value.map_public_ip_on_launch
  tags                    = each.value.tags
}
