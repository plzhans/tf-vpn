module "eip" {
  source   = "../../modules/aws/eip"
  for_each = var.eips

  name = each.value.name
  tags = each.value.tags
}
