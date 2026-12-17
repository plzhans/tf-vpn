# ---------------------------------------------------------
# VPN 노드 공통 설정 (env.hcl vpn_regions 의 리전마다 한 벌씩)
#   instance : 보안 그룹, EIP, EC2, WireGuard (modules/aws/vpn-node/instance)
#   - 리전별 값(network, tunnel_cidr) 은 env.hcl 의 vpn_regions
#   - WireGuard 서버 공통 값(port, client_dns) 은 env.hcl 의 wireguard_server
# ---------------------------------------------------------
locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))

  name_prefix = local.env_vars.locals.prefix

  # ---- 인스턴스 ----
  instance = {
    instance_type     = "t4g.nano" # 가장 저렴한 인스턴스 (arm64)
    ami_ssm_parameter = "/aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id"

    # 보안 그룹은 WireGuard(UDP) 만 연다. SSH 는 열지 않는다 (접속은 SSM Session Manager)
    # CloudWatch Agent: 지표(메모리, 디스크) + 로그(user-data, wg-sync). 로그 그룹은 노드 리전에 만든다
    #   모듈 기본은 끔. 이 노드는 켠다 (지표 / 로그 비용이 조금 생긴다)
    cloudwatch_agent = {
      enabled            = true
      log_group_name     = "/${local.env_vars.locals.prefix}/${local.env_vars.locals.env}/vpn-node"
      log_retention_days = 7
    }

    wireguard_ingress_cidrs = ["0.0.0.0/0"] # WireGuard(UDP) 접속 허용 대역 (클라이언트 위치를 모르니 전체)

    # WireGuard (userdata 템플릿 변수)
    #   키는 기본 리전(AWS_REGION) 의 SSM Parameter Store (경로는 env.hcl 의 wireguard_parameter_prefix)
    #   서버 키 파라미터는 vpn-server-key 유닛이 만들고, 키 값은 처음 뜬 노드가 채운다
    #   클라이언트를 추가 / 삭제하면 노드가 5분 안에 반영한다 (재배포 불필요)
    wireguard = local.env_vars.locals.wireguard_server
  }
}
