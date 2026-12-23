include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

locals {
  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  region_files = fileset(get_terragrunt_dir(), "region_*.hcl")
  regions = merge([
    for file in local.region_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.account_region
  ]...)
}

inputs = {
  regions = local.regions
}
