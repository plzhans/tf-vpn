include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  region_files = fileset(get_terragrunt_dir(), "region_*.hcl")
  regions = merge([
    for file in local.region_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.region
  ]...)
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/account-region"
}

# opt-in 리전을 계정에서 켠다 (끄지 않는다). vpn-node stack 이 이 유닛 뒤에 돈다
inputs = {
  regions = local.regions
}
