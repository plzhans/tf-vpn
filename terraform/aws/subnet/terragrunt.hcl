include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

# validate는 backend 없이(-backend=false) 돌기 때문에, output 조회 자체를 건너뛰고 mock을 사용함
dependency "vpc" {
  config_path = "../vpc"

  mock_outputs                            = { vpcs = { vpn = { id = "vpc-00000000" } } }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "destroy"]
  skip_outputs                            = contains(["validate", "init"], get_terraform_command())
}

locals {
  # 이 디렉토리의 subnet_*.hcl 파일을 모두 수집
  subnets = merge({}, [
    for file in fileset(get_terragrunt_dir(), "subnet_*.hcl") :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.subnet
  ]...)
}

inputs = {
  # vpc_key → vpc_id
  subnets = {
    for k, v in local.subnets : k => merge(v, {
      vpc_id = dependency.vpc.outputs.vpcs[v.vpc_key].id
    })
  }
}
