locals {
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  # _global 에는 환경 층이 없다
  env      = try(read_terragrunt_config(find_in_parent_folders("env.hcl")).locals, {})
  env_name = try(local.env.env, "GLOBAL")
  project  = try(local.env.project, "")

  # 스택 유닛은 provider_region 값 (노드 리전, 또는 메인 리전 SSM / opt-in 켜기)
  # 환경 유닛은 메인 리전, _global 은 state 리전
  values_file     = "${get_terragrunt_dir()}/terragrunt.values.hcl"
  provider_region = try(read_terragrunt_config(local.values_file).provider_region, local.env.aws_main_region, local.account.state_region)

  # 바꾸면 lock 파일 재생성
  provider_version = "6.69.1"
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOT
provider "aws" {
  region              = "${local.provider_region}"
  # 아직 안 켠 opt-in 리전은 그 리전 STS 가 거절한다
  sts_region          = "${local.account.state_region}"
  # provider 가 모르는 신규 리전 (sa-west-1 등)
  skip_region_validation = true
  allowed_account_ids = ["${local.account.aws_account_id}"]
%{if local.account.terraform_role_arn != ""~}
  assume_role {
    role_arn = "${local.account.terraform_role_arn}"
  }
%{endif~}
  default_tags {
    tags = {
%{if local.project != ""~}
      Project     = "${local.project}"
%{endif~}
      Environment = "${local.env_name}"
      ManagedBy   = "Terraform"
    }
  }
}
EOT
}

generate "versions" {
  path      = "versions_override.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOT
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "${local.provider_version}"
    }
  }
}
EOT
}
