# ---------------------------------------------------------
# WireGuard 서버 키 파라미터 (기본 리전의 SSM Parameter Store, 모든 VPN 리전 공용)
#   - key = 논리 이름. output parameters["<key>"] 로 조회한다
#   - 값은 UNSET 으로 시작하고 처음 뜬 노드가 채운다. 이후 수정은 추적하지 않고, 삭제는 막는다 (ssm-parameter-retained)
#   - 경로 앞부분은 env.hcl 의 wireguard_parameter_prefix (예: /hvpn/prod/wireguard)
# ---------------------------------------------------------
locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  path     = local.env_vars.locals.wireguard_parameter_prefix

  parameters = {
    # 서버 개인키: write-only 라 state 에 값이 없다
    server-private-key = {
      name          = "${local.path}/server/private-key"
      description   = "WireGuard server private key (all regions). UNSET = 처음 뜬 노드가 생성"
      type          = "SecureString"
      initial_value = "UNSET"
      write_only    = true
    }

    # 서버 공개키: 노드가 개인키에 맞춰 덮어쓴다 (클라이언트 설정의 피어 공개키)
    server-public-key = {
      name          = "${local.path}/server/public-key"
      description   = "WireGuard server public key (all regions)"
      type          = "String"
      initial_value = "UNSET"
    }
  }
}
