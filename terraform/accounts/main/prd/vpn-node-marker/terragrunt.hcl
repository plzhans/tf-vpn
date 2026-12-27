include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  env_dir  = dirname(find_in_parent_folders("env.hcl"))
  deployed = read_terragrunt_config("${local.env_dir}/vpn-node/deployed_regions.hcl").locals

  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  parameter_files = fileset(get_terragrunt_dir(), "ssm_*.hcl")
  parameters = merge([
    for file in local.parameter_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.parameter
  ]...)
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/ssm-parameter"
}

# 리전 기록은 그 리전 리소스를 다 지운 뒤에만 지운다 (destroy 에서도 남겨 다음 apply 가 정리)
exclude {
  if      = true
  actions = ["destroy"]
}

# 리전 유닛 apply 가 실패하면 이 유닛도 돌지 않아 기록이 남는다
dependencies {
  paths = flatten([for r in keys(local.deployed.stack_regions) : [
    for u in ["availability-zones", "network", "security-group", "node-deregister", "node-deregister-rule", "node"] :
    "${local.env_dir}/vpn-node/.terragrunt-stack/${r}/.terragrunt-stack/${u}"
  ]])
}

inputs = {
  parameters = local.parameters
}
