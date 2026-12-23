locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  env      = read_terragrunt_config("${local.root_dir}/env.hcl").locals

  # 스택(terragrunt.stack.hcl)이 리전 이름 폴더로 만든다
  node_region = basename(get_terragrunt_dir())
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
provider "aws" {
  region              = "${local.node_region}"
  # 아직 안 켠 opt-in 리전은 그 리전 STS 가 거절한다
  sts_region          = "${local.env.aws_main_region}"
  # provider 가 모르는 신규 리전 (sa-west-1 등) 도 com.hcl 에 있다
  skip_region_validation = true
  allowed_account_ids = ["${local.env.aws_account_id}"]
%{if local.env.terraform_role_arn != ""~}
  assume_role {
    role_arn = "${local.env.terraform_role_arn}"
  }
%{endif~}
  default_tags {
    tags = {
      Project            = "${local.env.project}"
      Environment        = "${local.env.env}"
      ManagedByTerraform = "True"
    }
  }
}
EOF
}

generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "${local.env.aws_provider_version}"
    }
  }
}
EOF
}
