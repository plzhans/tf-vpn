# destroy 는 state 에서만 빠지고 리전은 켜진 채로 남는다 (provider 가 끄지 않음)
resource "aws_account_region" "this" {
  for_each = var.regions

  region_name = each.value.region_name
  enabled     = true
}
