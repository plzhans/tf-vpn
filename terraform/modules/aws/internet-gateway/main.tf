resource "aws_internet_gateway" "this" {
  for_each = var.internet_gateways

  vpc_id = each.value.vpc_id

  tags = merge(var.tags, each.value.tags, { Name = each.value.name })
}
