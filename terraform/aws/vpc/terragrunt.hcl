include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

locals {
  # 이 디렉토리의 vpc_*.hcl 파일을 모두 수집
  vpcs = merge({}, [
    for file in fileset(get_terragrunt_dir(), "vpc_*.hcl") :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.vpc
  ]...)
}

inputs = {
  vpcs = local.vpcs
}
