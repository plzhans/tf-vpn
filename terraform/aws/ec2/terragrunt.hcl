include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

# 인터넷 라우트가 먼저 있어야 userdata(apt-get) 가 성공한다
dependencies {
  paths = ["../rtb"]
}

# validate는 backend 없이(-backend=false) 돌기 때문에, output 조회 자체를 건너뛰고 mock을 사용함
dependency "subnet" {
  config_path = "../subnet"

  mock_outputs                            = { subnets = { vpn-public-a = { id = "subnet-00000000" } } }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "destroy"]
  skip_outputs                            = contains(["validate", "init"], get_terraform_command())
}

dependency "sg" {
  config_path = "../sg"

  mock_outputs                            = { security_groups = { wireguard = { id = "sg-00000000" } } }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "destroy"]
  skip_outputs                            = contains(["validate", "init"], get_terraform_command())
}

dependency "iam" {
  config_path = "../iam"

  mock_outputs                            = { instance_profiles = { wireguard = { name = "mock-profile" } } }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "destroy"]
  skip_outputs                            = contains(["validate", "init"], get_terraform_command())
}

dependency "eip" {
  config_path = "../eip"

  mock_outputs                            = { eips = { wireguard = { allocation_id = "eipalloc-00000000", public_ip = "0.0.0.0" } } }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "destroy"]
  skip_outputs                            = contains(["validate", "init"], get_terraform_command())
}

locals {
  # 이 디렉토리의 ec2_*.hcl 파일을 모두 수집
  ec2s = merge({}, [
    for file in fileset(get_terragrunt_dir(), "ec2_*.hcl") :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.ec2
  ]...)
}

inputs = {
  # subnet_key / sg_keys / instance_profile_key → ID, userdata 템플릿 렌더링 (EIP 를 public_ip 로 주입)
  ec2s = {
    for k, v in local.ec2s : k => merge(v, {
      subnet_id            = dependency.subnet.outputs.subnets[v.subnet_key].id
      security_group_ids   = [for sk in try(v.sg_keys, []) : dependency.sg.outputs.security_groups[sk].id]
      iam_instance_profile = try(v.instance_profile_key, null) != null ? dependency.iam.outputs.instance_profiles[v.instance_profile_key].name : null
      user_data = try(v.user_data_template, null) != null ? templatefile(
        "${get_terragrunt_dir()}/templates/${v.user_data_template}",
        merge(v.user_data_vars, {
          public_ip = try(v.eip_key, null) != null ? dependency.eip.outputs.eips[v.eip_key].public_ip : ""
        })
      ) : null
    })
  }

  # eip_key 가 있는 인스턴스만 EIP 연결
  eip_associations = {
    for k, v in local.ec2s : k => {
      ec2_key       = k
      allocation_id = dependency.eip.outputs.eips[v.eip_key].allocation_id
    } if try(v.eip_key, null) != null
  }
}
