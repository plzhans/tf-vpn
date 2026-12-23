include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "region" { path = "${dirname(find_in_parent_folders("com.hcl"))}/units/aws/region.hcl" }

locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  env      = read_terragrunt_config("${local.root_dir}/env.hcl").locals

  code_dir = "${dirname(find_in_parent_folders("com.hcl"))}/units/aws/vpn-network"

  node_region = basename(get_terragrunt_dir())
  node        = read_terragrunt_config("${local.root_dir}/vpn-node/node_config.hcl").locals.regions[local.node_region]
  enabled     = local.node.network_enabled
  shared_vpc  = local.enabled && local.node.shared_vpc

  vpc_egress = read_terragrunt_config("${local.root_dir}/vpn-network/network_vpc_egress.hcl").locals
}

# 무료라 노드를 지워도 남긴다. 다시 켤 때 그대로 쓴다
exclude {
  if      = get_env("DESTROY_ALL", "false") != "true"
  actions = ["destroy"]
}

terraform {
  source = local.code_dir
}

dependency "vpc" {
  config_path = "${local.root_dir}/vpc"
  enabled     = local.shared_vpc

  skip_outputs = contains(["validate", "init", "providers", "render"], get_terraform_command())

  mock_outputs = {
    vpc_ids = { main = "vpc-00000000000000000" }
    igw_ids = { main = "igw-00000000000000000" }
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
}

dependencies {
  paths = ["${local.root_dir}/account-region"]
}

inputs = merge(
  {
    region         = local.node_region
    region_numbers = { for r, v in local.env.vpn.regions : r => local.env.com.aws_regions[r].number }
  },
  { for name, value in {
    vpc = { for k, v in local.vpc_egress.vpc : k => merge(v, local.shared_vpc ? {
      vpc_id = dependency.vpc.outputs.vpc_ids["main"]
      igw_id = dependency.vpc.outputs.igw_ids["main"]
    } : {}) }
    vpc_security_group = local.vpc_egress.vpc_security_group
    instance_type      = local.node.instance_type
  } : name => value if local.enabled },
)
