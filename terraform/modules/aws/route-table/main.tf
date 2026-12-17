locals {
  # 라우트 (key = 테이블key/목적지 CIDR)
  routes = { for r in flatten([
    for k, t in var.route_tables : [for route in t.routes : merge(route, { key = "${k}/${route.destination_cidr_block}", table = k })]
  ]) : r.key => r }

  # 서브넷 연결 (key = 테이블key/서브넷 논리 이름. plan 시점에 알 수 있어야 함)
  associations = { for a in flatten([
    for k, t in var.route_tables : [for name, subnet_id in t.subnet_ids : { key = "${k}/${name}", table = k, subnet_id = subnet_id }]
  ]) : a.key => a }
}

resource "aws_route_table" "this" {
  for_each = var.route_tables

  vpc_id = each.value.vpc_id

  tags = merge(var.tags, each.value.tags, { Name = each.value.name })
}

resource "aws_route" "this" {
  for_each = local.routes

  route_table_id         = aws_route_table.this[each.value.table].id
  destination_cidr_block = each.value.destination_cidr_block

  gateway_id           = each.value.gateway_id
  nat_gateway_id       = each.value.nat_gateway_id
  transit_gateway_id   = each.value.transit_gateway_id
  network_interface_id = each.value.network_interface_id
}

resource "aws_route_table_association" "this" {
  for_each = local.associations

  subnet_id      = each.value.subnet_id
  route_table_id = aws_route_table.this[each.value.table].id
}
