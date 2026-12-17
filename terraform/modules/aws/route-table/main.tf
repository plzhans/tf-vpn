resource "aws_route_table" "this" {
  vpc_id = var.vpc_id

  tags = merge(var.tags, { Name = var.name })
}

# 라우트 (key = 목적지 CIDR)
resource "aws_route" "this" {
  for_each = { for r in var.routes : r.destination_cidr_block => r }

  route_table_id         = aws_route_table.this.id
  destination_cidr_block = each.value.destination_cidr_block

  gateway_id           = each.value.gateway_id
  nat_gateway_id       = each.value.nat_gateway_id
  transit_gateway_id   = each.value.transit_gateway_id
  network_interface_id = each.value.network_interface_id
}

# 서브넷 연결 (key 는 plan 시점에 알 수 있는 논리 이름이어야 함)
resource "aws_route_table_association" "this" {
  for_each = var.subnet_ids

  subnet_id      = each.value
  route_table_id = aws_route_table.this.id
}
