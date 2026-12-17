module "route_table" {
  source   = "../../modules/aws/route-table"
  for_each = var.route_tables

  name       = each.value.name
  vpc_id     = each.value.vpc_id
  routes     = each.value.routes
  subnet_ids = each.value.subnet_ids
  tags       = each.value.tags
}
