# ---------------------------------------------------------
# WireGuard 서버 키 (모든 VPN 리전 공용, 기본 리전의 SSM Parameter Store)
#   - 파라미터만 만든다. 값은 UNSET 으로 시작하고, 처음 뜬 VPN 노드가 키를 만들어 채운다
#   - 값 수정은 추적하지 않는다 (개인키 value_wo → state 에 없음, 공개키 ignore_changes)
#   - destroy 에서 제외 + prevent_destroy (매일 destroy 해도 서버 키가 유지되어 클라이언트 설정이 그대로)
# ---------------------------------------------------------
include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

# run --all destroy (CI destroy / 야간 destroy) 에서 이 유닛을 건너뛴다
exclude {
  if      = true
  actions = ["destroy"]
}

inputs = {
  # key = 논리 이름 → 파라미터 설정 (vpn_server_key.hcl)
  parameters = read_terragrunt_config("${get_terragrunt_dir()}/vpn_server_key.hcl").locals.parameters
}
