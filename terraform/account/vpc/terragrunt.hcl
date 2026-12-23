include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

locals {
  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  vpc_files = fileset(get_terragrunt_dir(), "vpc_*.hcl")
  vpcs = merge([
    for file in local.vpc_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.vpc
  ]...)
}

inputs = {
  vpcs = local.vpcs
}
