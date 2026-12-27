locals {
  conf = read_terragrunt_config("${get_terragrunt_dir()}/conf.hcl").locals

  vpn = local.conf.env.vpn
  # egress 를 켠 리전. hvpn-admin 은 이 파라미터가 있는 리전을 노드를 켠 리전으로 본다
  node_regions = [for region, r in local.vpn.regions : region if try(r.egress.enabled, false) == true]

  parameter = { for region in local.node_regions : "node-${region}" => {
    name        = "${local.conf.path}/CONFIG/NODES/${region}"
    description = "VPN node client settings for ${region} (port, tunnel, dns)"
    value = jsonencode({
      port        = local.vpn.tunnel_port
      tunnel_cidr = local.conf.env.vpn_networks[region].tunnel_cidr
      dns         = local.conf.env.vpn_networks[region].tunnel_dns
      # ::/0 을 빼면 IPv6 는 터널 밖으로 샌다
      # (노드에 IPv6 가 없어 버려지고 앱이 IPv4 로 다시 붙는다)
      allowed_ips = "0.0.0.0/0, ::/0"
    })
  } }
}
