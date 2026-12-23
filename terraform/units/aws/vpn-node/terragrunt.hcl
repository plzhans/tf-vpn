include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "region" { path = "${dirname(find_in_parent_folders("com.hcl"))}/units/aws/region.hcl" }

locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  env      = read_terragrunt_config("${local.root_dir}/env.hcl").locals

  code_dir   = "${dirname(find_in_parent_folders("com.hcl"))}/units/aws/vpn-node"
  config_dir = "${local.root_dir}/vpn-node"

  node_region = basename(get_terragrunt_dir())
  enabled     = read_terragrunt_config("${local.config_dir}/node_config.hcl").locals.regions[local.node_region].egress_enabled

  ec2_egress        = read_terragrunt_config("${local.config_dir}/node_ec2_egress.hcl").locals
  eip_egress        = read_terragrunt_config("${local.config_dir}/node_eip_egress.hcl").locals
  cloudwatch_egress = read_terragrunt_config("${local.config_dir}/node_cloudwatch_egress.hcl").locals
}

exclude {
  if      = local.env.vpn.node.skip && contains(["plan", "apply", "refresh", "import"], get_terraform_command())
  actions = ["all"]
}

terraform {
  source = local.code_dir
}

dependency "network" {
  config_path = "${local.root_dir}/vpn-network/.terragrunt-stack/${local.node_region}"
  enabled     = local.enabled

  skip_outputs = contains(["validate", "init", "providers", "render"], get_terraform_command())

  mock_outputs = {
    vpc_id             = "vpc-00000000000000000"
    subnet_ids         = ["subnet-00000000000000000"]
    security_group_ids = { EGRESS = "sg-00000000000000000" }
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
}

dependencies {
  paths = ["${local.root_dir}/ssm-parameter", "${local.root_dir}/iam"]
}

inputs = { for name, value in {
  ec2_asg = { for k, v in local.ec2_egress.ec2_asg : k => merge(v, {
    # 노드를 안 켠 리전은 dependency 가 꺼져 outputs 가 없다 (이 값은 버려진다)
    subnet_ids         = try(dependency.network.outputs.subnet_ids, [])
    security_group_ids = try([dependency.network.outputs.security_group_ids[k]], [])
  }) }
  eip        = local.eip_egress.eip
  cloudwatch = local.cloudwatch_egress.cloudwatch
} : name => value if local.enabled }
