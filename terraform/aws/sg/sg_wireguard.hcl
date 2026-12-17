locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  prefix   = local.env_vars.locals.prefix

  # WireGuard 포트는 ec2_wireguard.hcl 한 곳에서 관리
  wireguard_port = read_terragrunt_config(find_in_parent_folders("ec2/ec2_wireguard.hcl")).locals.wireguard_conf.port

  wireguard_ingress_cidrs = ["0.0.0.0/0"] # WireGuard(UDP) 접속 허용 대역 (클라이언트 위치를 모르니 전체)
  ssh_ingress_cidrs       = []            # SSH 허용 대역 (기본 비활성. Session Manager 로 접속)

  sg = {
    wireguard = {
      name        = "${local.prefix}-sg-wireguard"
      description = "WireGuard VPN server"
      vpc_key     = "vpn" # vpc/vpc_*.hcl 의 key

      ingress_rules = concat(
        [for cidr in local.wireguard_ingress_cidrs : {
          description = "WireGuard"
          ip_protocol = "udp"
          from_port   = local.wireguard_port
          to_port     = local.wireguard_port
          cidr_ipv4   = cidr
        }],
        [for cidr in local.ssh_ingress_cidrs : {
          description = "SSH"
          ip_protocol = "tcp"
          from_port   = 22
          to_port     = 22
          cidr_ipv4   = cidr
        }],
      )

      egress_rules = [
        { description = "All outbound", ip_protocol = "-1", cidr_ipv4 = "0.0.0.0/0" }
      ]
    }
  }
}
