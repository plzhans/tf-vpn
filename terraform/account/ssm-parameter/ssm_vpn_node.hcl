locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  env      = read_terragrunt_config("${local.root_dir}/env.hcl").locals

  path = read_terragrunt_config("${get_terragrunt_dir()}/conf.hcl").locals.path
  node = read_terragrunt_config("${local.root_dir}/vpn-node/node_config.hcl").locals

  # endpoint 는 vpn-node-dns 레코드 이름과 맞춘다
  # 비면 hvpn-admin 이 노드 EIP 를 조회한다
  domain = local.env.vpn.node.domain

  parameter = { for r, v in local.node.regions : "node-${r}" => {
    name        = "${local.path}/CONFIG/NODES/${r}"
    description = "VPN node client settings for ${r} (endpoint host, port, tunnel, dns)"
    value = jsonencode({
      endpoint    = local.domain == "" ? "" : "${lower(v.node_id)}.${local.domain}"
      port        = local.node.wireguard.port
      tunnel_cidr = v.tunnel_cidr
      dns         = v.client_dns
      allowed_ips = local.node.client_allowed_ips
    })
  } if v.egress_enabled }
}
