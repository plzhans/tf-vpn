# ---------------------------------------------------------
# 전체 공통 설정
#   - 공통 상수 / 이름 규칙
#   - Terraform Remote State
#   - 각 유닛은 include "com_vars" 로 이 파일을 가져간다
#   - 환경 값(리전, prefix, 계정)은 가장 가까운 env.hcl (예: aws/env.hcl) 에서 읽는다
#     (env.hcl 은 com.hcl 을 읽지 않는다. 서로 읽으면 순환 참조)
# ---------------------------------------------------------
locals {
  env_locals = try(read_terragrunt_config(find_in_parent_folders("env.hcl")).locals, {})

  # AWS 리전 코드 (리소스 이름 접미사). 리전을 추가하면 여기에 한 줄 더한다
  aws_region_codes = {
    "ap-northeast-2" = "apne2"
    "ap-northeast-1" = "apne1"
    "us-east-1"      = "use1"
    "ap-southeast-2" = "apse2"
  }
  aws_region_code = local.aws_region_codes[local.env_locals.aws_region]

  # terraform state 버킷 (S3 버킷 이름은 전역 유일해야 해서 계정 ID 포함)
  #   예) hans-tfstate-123456789012-apne2
  state_bucket = "${local.env_locals.prefix}-tfstate-${local.env_locals.aws_account_id}-${local.aws_region_code}"
  state_region = local.env_locals.aws_region
}

# terraform/ 를 통째로 캐시에 복사하고 각 유닛 경로(예: aws/vpc)에서 실행한다
#   → 유닛 main.tf 의 상대 경로 모듈(../../modules/...) 이 캐시 안에서도 유지됨
terraform {
  source = "${get_parent_terragrunt_dir()}//${path_relative_to_include()}"
}

remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket = local.state_bucket
    key    = "${path_relative_to_include()}/terraform.tfstate"
    region = local.state_region

    encrypt      = true
    use_lockfile = true

    # 버킷이 없으면 terragrunt 가 생성 (terraform 이 만들지 않아 provider default_tags 가 붙지 않으므로 직접 지정)
    disable_bucket_update = false
    s3_bucket_tags = {
      ManagedByTerraform = "True"
    }
  }
}
