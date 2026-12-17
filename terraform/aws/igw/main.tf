module "internet_gateway" {
  source   = "../../modules/aws/internet-gateway"
  for_each = var.igws

  name   = each.value.name
  vpc_id = each.value.vpc_id
  tags   = each.value.tags
}
