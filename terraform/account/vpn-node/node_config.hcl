locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  env      = read_terragrunt_config("${local.root_dir}/env.hcl").locals

  name_prefix = local.env.name_prefix

  # 리전당 노드 하나 (터널 대역이 리전 단위)
  node_key    = "EGRESS"
  node_number = 1

  cloudwatch = {
    enabled        = local.env.vpn.node.cloudwatch_enabled
    log_group_name = "/${local.env.name_prefix}/${local.node_key}"
    retention_days = local.env.vpn.node.cloudwatch_logs_retention_days
  }

  # 클라이언트 위치를 몰라 전체 허용
  wireguard_ingress_cidrs = ["0.0.0.0/0"]

  wireguard = local.env.vpn.wireguard

  # ::/0 을 빼면 IPv6 는 터널 밖으로 샌다
  # (노드에 IPv6 가 없어 버려지고 앱이 IPv4 로 다시 붙는다)
  client_allowed_ips = "0.0.0.0/0, ::/0"

  shared_vpc_cidr = read_terragrunt_config("${local.root_dir}/vpc/vpc_main.hcl").locals.vpc.main.cidr

  wireguard_parameter_prefix = read_terragrunt_config("${local.root_dir}/ssm-parameter/conf.hcl").locals.path

  vpc_cidrs = { for r, c in local.env.com.aws_regions : r =>
    cidrsubnet(local.env.vpn.pool.vpc, 24 - tonumber(split("/", local.env.vpn.pool.vpc)[1]), c.number)
  }
  tunnel_cidrs = { for r, c in local.env.com.aws_regions : r =>
    cidrsubnet(local.env.vpn.pool.tunnel, 24 - tonumber(split("/", local.env.vpn.pool.tunnel)[1]), c.number)
  }

  # 터널은 VPC 밖: AWS 쪽에서 클라이언트로 가는 경로가 없다
  regions = { for r, c in local.env.com.aws_regions : r => {
    network_enabled = contains(keys(local.env.vpn.regions), r)
    # true 로 적었을 때만 노드를 만든다
    egress_enabled    = try(local.env.vpn.regions[r].egress.enabled, false) == true
    instance_type     = try(local.env.vpn.regions[r].egress.instance_type, local.env.vpn.node.instance_type)
    ami_ssm_parameter = try(local.env.vpn.regions[r].egress.ami_ssm_parameter, local.env.vpn.node.ami_ssm_parameter)
    vpc_cidr          = local.vpc_cidrs[r]
    tunnel_cidr       = local.tunnel_cidrs[r]
    code              = upper(c.short_code)
    node_id           = "${upper(c.short_code)}-${format("%03d", local.node_number)}"
    shared_vpc        = r == local.env.aws_main_region
    # AWS DNS 는 VPC 기본 대역 + 2 에만 있다 (보조 CIDR 에는 없음)
    client_dns = coalesce(local.env.vpn.wireguard.client_dns, cidrhost(r == local.env.aws_main_region ? local.shared_vpc_cidr : local.vpc_cidrs[r], 2))
  } }
}
