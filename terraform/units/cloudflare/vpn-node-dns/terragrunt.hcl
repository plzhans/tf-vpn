include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  com      = read_terragrunt_config(find_in_parent_folders("com.hcl")).locals

  conf     = read_terragrunt_config(find_in_parent_folders("conf.hcl")).locals
  code_dir = "${dirname(find_in_parent_folders("com.hcl"))}/units/cloudflare/vpn-node-dns"

  # cloudflare/vpn-node-dns/terragrunt.stack.hcl 이 리전 이름 폴더로 만든다
  node_region = basename(get_terragrunt_dir())

  vpn_node_domain = trimspace(get_env("VPN_NODE_DOMAIN", ""))
  # aws env.hcl vpn.node.skip 과 같은 변수
  skip_vpn_node = lower(get_env("VPN_NODE_SKIP", "false")) == "true"

  # skip 조건은 units/aws/vpn-node/terragrunt.hcl 과 맞춘다
  tf_command    = get_terraform_command()
  no_domain     = local.vpn_node_domain == "" && !contains(["validate", "init"], local.tf_command)
  node_skipped  = local.skip_vpn_node && contains(["plan", "apply", "refresh", "import"], local.tf_command)
  skip_this_run = local.no_domain || local.node_skipped

  # 마지막 두 라벨. co.kr 같은 zone 은 CLOUDFLARE_ZONE
  zone_name = coalesce(trimspace(get_env("CLOUDFLARE_ZONE", "")), try(regex("[^.]+[.][^.]+$", local.vpn_node_domain), local.vpn_node_domain), "-")

  short_code = local.com.aws_regions[local.node_region].short_code
}

terraform {
  source = local.code_dir
}

# 레코드는 destroy 로 지우지 않는다 (DESTROY_ALL 도). 없어지면 기기가 NXDOMAIN 을 30분 캐시한다
# (무료 존이라 SOA 를 못 줄임). 지우려면 env.hcl 에서 그 리전 egress 를 끄고 apply
exclude {
  if      = true
  actions = local.skip_this_run ? ["all"] : ["destroy"]
}

dependency "vpn_node" {
  config_path = "${local.root_dir}/vpn-node/.terragrunt-stack/${local.node_region}"

  skip_outputs = contains(["validate", "init", "providers", "render"], get_terraform_command())

  mock_outputs = {
    endpoints = {}
  }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
}

inputs = {
  zone_name = local.zone_name

  # ssm_vpn_node.hcl endpoint 와 같은 이름
  records = { for k, e in dependency.vpn_node.outputs.endpoints : k => {
    name    = "${local.short_code}-${format("%03d", e.number)}.${local.vpn_node_domain}"
    type    = "A"
    content = e.ip
    ttl     = local.conf.ttl
    # 프록시는 UDP 를 통과시키지 않는다
    proxied = false
    comment = "vpn node ${local.short_code}/${k} (ManagedByTerraform)"
  } }
}
