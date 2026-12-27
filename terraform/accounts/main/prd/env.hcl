locals {
  regions = read_terragrunt_config(find_in_parent_folders("regions.hcl")).locals.aws_regions

  project = "HVPN"
  # 리소스 이름 앞 <prefix>-<env>. 계정 전역 (_global) 은 이 환경 것이 아니라 prefix 없이
  prefix      = upper(coalesce(get_env("PREFIX", ""), "HVPN"))
  env         = upper(coalesce(get_env("ENV", ""), "PRD"))
  name_prefix = "${local.prefix}-${local.env}"

  # vpc, ssm-parameter, account-region 리전. 다 내렸다가 다른 리전으로 올릴 때 바꾼다
  # vpc 를 destroy 한 뒤 바꾼다 (아니면 옛 리전에 남는다)
  aws_main_region = lower(coalesce(get_env("AWS_MAIN_REGION", ""), "ap-south-1"))

  vpn = {
    # VPN 리전 (regions.hcl 표에 있는 이름). 있으면 네트워크 (무료), egress.enabled = true 면 노드까지
    # 지우면 apply 가 그 리전 것을 지운다. opt-in 리전 (하이데라바드 등) 은 apply 가 계정에서 켠다
    # egress 에서 vpn.node 의 instance_type / ami_ssm_parameter 를 덮어쓸 수 있다
    # egress 노드 대수 (ASG): min / max 는 빠지면 1, desired 는 빠지면 min
    regions = {
      "ap-south-1" = { egress = { enabled = true } }
      # "ap-south-1" = { egress = { enabled = true, max = 3, desired = 2 } }
      # "ap-northeast-1" = { egress = { enabled = true, instance_type = "t3.nano", ami_ssm_parameter = ".../amd64/..." } }
    }

    # 대역: 10.0/16 vpc, 10.64/16 노드 VPC, 10.65/16 터널
    # 172.16/12, 192.168/16, 100.64/10 은 클라이언트 LAN / 통신사와 겹치기 쉬워 안 씀
    # 같은 계정에 환경을 더 두면 겹치지 않게 바꾼다

    # 노드 VPC. 리전마다 regions.hcl octet 번째 /24
    vpc_cidr = "10.64.0.0/16"

    # WireGuard 터널. 대역은 리전마다 octet 번째 /24
    tunnel_cidr = "10.65.0.0/16"
    tunnel_port = 51820
    # 기기가 터널 안에서 쓰는 DNS
    # null 이면 노드 VPC DNS (.2). 클라이언트 LAN 이 같은 대역이면 질의가 LAN 으로 빠져 실패한다
    tunnel_dns = "1.1.1.1"

    node = {
      # AMI 아키텍처와 맞춘다 (t4g = arm64)
      instance_type     = "t4g.nano"
      ami_ssm_parameter = "/aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id"

      # 과금이라 기본 끔
      cloudwatch_enabled = false
      # 로그 보관 일수. 빼면 1 (CloudWatch 최소)
      # cloudwatch_logs_retention_days = 7

      # userdata 가 바뀌어 노드를 바꿀 때 (ASG instance refresh). 노드 1대 기준
      #   0 / 100: 끄고 띄운다 (수 분 끊김)
      #   100 / 200: 새 노드를 먼저 띄우고 끈다 (몇 분 2대 과금). 노드 IP 가 바뀌어 기기 설정은 다시 받는다
      refresh_min_healthy_percentage = 0
      refresh_max_healthy_percentage = 100
      # 새 노드 설치가 끝날 때까지 이전 노드를 두는 시간 (초)
      refresh_instance_warmup = 300

      # 노드 / node_deregister 함수를 plan / apply 에서 건너뛴다 (로컬. zip 빌드 없이)
      # 있는 노드는 지우지 않는다
      skip = lower(get_env("VPN_NODE_SKIP", "false")) == "true"
    }
  }

  # 리전마다 vpn.vpc_cidr / tunnel_cidr 의 regions.hcl octet 번째 /24
  # vpn-node stack (노드 리전) 과 ssm-parameter (메인 리전 CONFIG/NODES) 가 같이 쓴다
  vpn_networks = { for region, r in local.regions : region => {
    vpc_cidr    = cidrsubnet(local.vpn.vpc_cidr, 24 - tonumber(split("/", local.vpn.vpc_cidr)[1]), r.octet)
    tunnel_cidr = cidrsubnet(local.vpn.tunnel_cidr, 24 - tonumber(split("/", local.vpn.tunnel_cidr)[1]), r.octet)
    # AWS DNS 는 VPC 대역 + 2
    tunnel_dns = coalesce(local.vpn.tunnel_dns, cidrhost(cidrsubnet(local.vpn.vpc_cidr, 24 - tonumber(split("/", local.vpn.vpc_cidr)[1]), r.octet), 2))
  } }

  # VPC Flow Logs (상시 VPC + 리전마다 노드 VPC). 과금이라 기본 끔
  # 켜면 VPN 사용자가 접속한 목적지 IP 도 남는다
  vpc_flow_logs = {
    # 로그 보관 일수. 기본값: 0 (안 만든다), 1 이상이면 켜진다
    # retention_days = 0
    # ALL / ACCEPT / REJECT. 기본값: ALL
    # traffic_type = "REJECT"
  }
  vpc_flow_logs_enabled = try(local.vpc_flow_logs.retention_days, 0) > 0

  # 로그 그룹을 직접 만든 KMS 키 (CMK) 로 암호화. 끄면 AWS 관리 키 (무료)
  # 키마다 월 $1: VPN 리전마다 하나, vpc_flow_logs 도 켜면 메인 리전에 하나 더
  # 켰다가 끄면 그동안 쌓인 로그는 못 읽는다
  logs_cmk_enabled = false

  # 런타임 / 메모리 등 함수 성격 값은 함수마다 lambda_<함수>.hcl
  lambda = {
    # 로그 보관 일수. 기본값: 1
    # logs_retention_days = 1
  }
}
