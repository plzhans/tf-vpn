# opt-in 리전만 켤 수 있어 AWS 에 opt-in 여부를 묻는다. 켠 뒤에도 opted-in 이라 목록이 안 바뀐다
data "aws_regions" "opt_in" {
  all_regions = true

  filter {
    name   = "opt-in-status"
    values = ["opted-in", "not-opted-in"]
  }
}

# destroy 는 state 에서만 빠지고 리전은 켜진 채로 남는다 (provider 가 끄지 않음)
resource "aws_account_region" "this" {
  for_each = { for k, r in var.regions : k => r if contains(data.aws_regions.opt_in.names, r.region_name) }

  region_name = each.value.region_name
  enabled     = true
}
