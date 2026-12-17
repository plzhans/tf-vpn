include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

# 서버 키 파라미터가 먼저 있어야 노드가 키를 채운다 (순서만. output 은 쓰지 않는다)
dependencies {
  paths = ["../vpn-server-key"]
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  conf = read_terragrunt_config("${get_terragrunt_dir()}/vpn_node.hcl").locals
}

inputs = {
  # 리전 → 노드 설정 (network / instance). 리전별 값은 env.hcl, 공통 값은 vpn_node.hcl
  nodes = {
    for r, v in local.env.vpn_regions : r => {
      name_prefix      = local.conf.name_prefix
      parameter_region = local.env.aws_region                 # WireGuard 키 보관 리전 (Parameter Store)
      parameter_prefix = local.env.wireguard_parameter_prefix # WireGuard 키 보관 경로

      # vpc_cidr 가 있으면 새로 만든다 (모듈의 create 플래그). 기존 ID 와 섞이면 모듈 검사에서 에러
      network = merge(v.network, {
        create = try(v.network.vpc_cidr, null) != null
        az     = "${r}${try(v.network.az_suffix, "a")}"
      })

      instance = merge(local.conf.instance, {
        wireguard = merge(local.conf.instance.wireguard, { tunnel_cidr = v.tunnel_cidr })
      })
    }
  }
}
