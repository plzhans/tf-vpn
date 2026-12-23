locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))

  conf        = read_terragrunt_config("${local.root_dir}/vpn-node/node_config.hcl").locals
  node_region = basename(get_original_terragrunt_dir())
  node        = local.conf.regions[local.node_region]

  vpc = {
    vpn = {
      name                        = "${local.conf.name_prefix}-VPC-EGRESS-${local.node.code}"
      cidr                        = local.node.vpc_cidr
      igw_name                    = "${local.conf.name_prefix}-IGW-EGRESS-${local.node.code}"
      public_route_table_name     = "${local.conf.name_prefix}-RTB-EGRESS-${local.node.code}-PUBLIC"
      default_security_group_name = "${local.conf.name_prefix}-SG-EGRESS-${local.node.code}-DEFAULT-UNUSED"
      # AZ 마다 하나 (units/aws/vpn-network/locals.tf). 이름 뒤에 -<AZ> 가 붙는다
      public_subnet = {
        name = "${local.conf.name_prefix}-SBN-EGRESS-${local.node.code}-PUBLIC"
        # 부팅 때 설치는 임시 공인 IP 로, EIP 는 userdata 가 붙인다
        map_public_ip_on_launch = true
      }
    }
  }

  # SSH 는 안 연다 (접속은 SSM Session Manager)
  sg_name = "${local.conf.name_prefix}-SG-${local.conf.node_key}-${local.node.code}"
  port    = local.conf.wireguard.port

  vpc_security_group = {
    (local.conf.node_key) = {
      name        = local.sg_name
      description = "WireGuard VPN server"
      ingress_rules = [for cidr in local.conf.wireguard_ingress_cidrs : {
        name        = "${local.sg_name}-IN-UDP-${local.port}"
        description = "WireGuard", ip_protocol = "udp", from_port = local.port, to_port = local.port, cidr_ipv4 = cidr
      }]
      egress_rules = [{
        name        = "${local.sg_name}-OUT-ALL"
        description = "All outbound", ip_protocol = "-1", cidr_ipv4 = "0.0.0.0/0"
      }]
    }
  }
}
