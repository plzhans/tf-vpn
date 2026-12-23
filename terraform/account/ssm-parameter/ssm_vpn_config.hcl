locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  env      = read_terragrunt_config("${local.root_dir}/env.hcl").locals

  path = read_terragrunt_config("${get_terragrunt_dir()}/conf.hcl").locals.path

  node        = read_terragrunt_config("${local.root_dir}/vpn-node/node_config.hcl").locals
  vpn_regions = sort([for r, v in local.node.regions : r if v.egress_enabled])
  # 메인 리전에 노드가 없으면 켠 리전 중 첫 번째
  default_region = contains(local.vpn_regions, local.env.aws_main_region) ? local.env.aws_main_region : try(local.vpn_regions[0], local.env.aws_main_region)

  parameter = {
    # SSM 은 빈 값을 못 받는다
    regions = {
      name        = "${local.path}/CONFIG/REGIONS"
      description = "VPN regions with a node (env.hcl vpn.regions egress.enabled)"
      type        = "StringList"
      value       = coalesce(join(",", local.vpn_regions), "NONE")
    }
    default-region = {
      name        = "${local.path}/CONFIG/DEFAULT-REGION"
      description = "Default VPN region for new devices (aws_main_region if enabled, else first of REGIONS)"
      value       = local.default_region
    }
  }
}
