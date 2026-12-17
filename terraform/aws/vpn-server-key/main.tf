# 기본 provider = 기본 리전 (AWS_REGION). 모든 VPN 노드가 이 리전의 파라미터를 읽는다
module "parameter" {
  source = "../../modules/aws/ssm-parameter-retained"

  parameters = var.parameters
}
