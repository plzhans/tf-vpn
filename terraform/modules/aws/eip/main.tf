# instance_id 가 있으면 그 인스턴스에 붙이고, null 이면 붙이지 않는다
#   인스턴스를 다시 만들어도 EIP 는 그대로 (새 인스턴스로 다시 붙는다) → IP 유지
resource "aws_eip" "this" {
  for_each = var.eips

  domain   = "vpc"
  instance = each.value.instance_id

  tags = merge(var.tags, each.value.tags, { Name = each.value.name })
}
