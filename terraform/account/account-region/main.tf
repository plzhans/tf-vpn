# opt-in 리전만 켤 수 있어 AWS 에 opt-in 여부를 묻는다. 켠 뒤에도 opted-in 이라 목록이 안 바뀐다
data "aws_regions" "opt_in" {
  all_regions = true

  filter {
    name   = "opt-in-status"
    values = ["opted-in", "not-opted-in"]
  }
}

module "account_region" {
  source = "../../../../../modules/aws/account-region"

  regions = { for k, v in var.regions : k => v if contains(data.aws_regions.opt_in.names, v.region_name) }
}
