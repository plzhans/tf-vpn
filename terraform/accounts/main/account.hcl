locals {
  aws_regions = read_terragrunt_config(find_in_parent_folders("regions.hcl")).locals.aws_regions

  aws_account_id     = get_env("AWS_ACCOUNT_ID")
  terraform_role_arn = get_env("TERRAFORM_ROLE_ARN", "")

  # 환경 메인 리전(env.hcl)과 따로: 메인 리전을 옮겨도 state 버킷은 남는다
  # _global 과 provider STS 도 이 리전 (opt-in 이 아닌 리전이어야 한다)
  state_region = lower(coalesce(get_env("STATE_REGION", ""), "ap-northeast-2"))

  # 계정의 모든 환경이 같이 쓴다. 바꾸면 기존 state 를 못 찾는다
  # 이미 있는 버킷이라 예전 이름 그대로 (환경에 속하지 않지만 prd 가 들어 있다)
  state_bucket = "hvpn-prd-tfstate-${local.aws_account_id}-${local.aws_regions[local.state_region].short_code}"

  budget = {
    period    = "DAILY"
    limit_usd = "0.01"
    email     = get_env("BUDGET_EMAIL", "")
  }
}
