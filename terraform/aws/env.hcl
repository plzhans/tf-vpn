# ---------------------------------------------------------
# AWS 환경 설정
#   - 이 폴더(aws/) 아래 모든 유닛이 include "env_vars" 로 가져간다
#   - 다른 인프라(gcp, azure 등)는 terraform/<cloud>/env.hcl 을 따로 둔다
#   - 리소스별 설정은 각 유닛 폴더의 <서비스>_<이름>.hcl (예: vpc/vpc_vpn.hcl, ec2/ec2_wireguard.hcl)
# ---------------------------------------------------------
locals {
  project = "vpn"
  # 루트 .env 의 ENVIRONMENT 에서 읽는다 (없거나 비어 있으면 prod)
  env = coalesce(get_env("ENVIRONMENT", ""), "prod")

  # 리소스 이름 프리픽스 (예: hans-vpc-vpn, hans-ec2-wireguard)
  # 루트 .env 의 RESOURCE_PREFIX 에서 읽는다 (없거나 비어 있으면 hvpn)
  prefix = coalesce(get_env("RESOURCE_PREFIX", ""), "hvpn")

  # 루트 .env 의 AWS_REGION 에서 읽는다 (없거나 비어 있으면 ap-northeast-2)
  # com.hcl 의 aws_region_codes 에 없는 리전이면 에러
  aws_region = coalesce(get_env("AWS_REGION", ""), "ap-northeast-2")

  # 배포 대상 계정 (provider 가 이 계정이 아니면 실패, state 버킷 이름에도 사용)
  # 루트 .env 의 AWS_ACCOUNT_ID 에서 읽는다 (없으면 에러)
  aws_account_id = get_env("AWS_ACCOUNT_ID")
}

# 버전 고정 - 전체 유닛 공통
generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.69.1"
    }
  }
}
EOF
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"

  contents = <<EOF
provider "aws" {
  region              = "${local.aws_region}"
  allowed_account_ids = ["${local.aws_account_id}"]

  default_tags {
    tags = {
      Project            = "${local.project}"
      Environment        = "${local.env}"
      ManagedByTerraform = "True"
    }
  }
}
EOF
}
