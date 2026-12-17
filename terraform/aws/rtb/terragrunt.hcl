include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

# validate는 backend 없이(-backend=false) 돌기 때문에, output 조회 자체를 건너뛰고 mock을 사용함
dependency "vpc" {
  config_path = "../vpc"

  mock_outputs                            = { vpcs = { vpn = { id = "vpc-00000000" } } }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "destroy"]
  skip_outputs                            = contains(["validate", "init"], get_terraform_command())
}

dependency "subnet" {
  config_path = "../subnet"

  mock_outputs                            = { subnets = { vpn-public-a = { id = "subnet-00000000" } } }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "destroy"]
  skip_outputs                            = contains(["validate", "init"], get_terraform_command())
}

dependency "igw" {
  config_path = "../igw"

  mock_outputs                            = { igws = { vpn = { id = "igw-00000000" } } }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "destroy"]
  skip_outputs                            = contains(["validate", "init"], get_terraform_command())
}

locals {
  # 이 디렉토리의 rtb_*.hcl 파일을 모두 수집
  rtbs = merge({}, [
    for file in fileset(get_terragrunt_dir(), "rtb_*.hcl") :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.rtb
  ]...)
}

inputs = {
  # vpc_key / subnet_keys / igw_key → ID
  route_tables = {
    for k, v in local.rtbs : k => merge(v, {
      vpc_id     = dependency.vpc.outputs.vpcs[v.vpc_key].id
      subnet_ids = { for sk in v.subnet_keys : sk => dependency.subnet.outputs.subnets[sk].id }
      routes = [
        for r in v.routes : merge(r, {
          gateway_id = try(r.igw_key, null) != null ? dependency.igw.outputs.igws[r.igw_key].id : null
        })
      ]
    })
  }
}
