resource "aws_eip" "this" {
  for_each = var.eips

  domain            = "vpc"
  instance          = each.value.instance_id
  network_interface = each.value.network_interface_id

  tags = merge(var.tags, each.value.tags, { Name = each.value.name })
}
