locals {
  com = read_terragrunt_config(find_in_parent_folders("com.hcl")).locals

  project = "HVPN"
  env     = upper(coalesce(get_env("ENV", ""), "PRD"))
  prefix  = upper(coalesce(get_env("PREFIX", ""), "HVPN"))

  aws_account_id     = get_env("AWS_ACCOUNT_ID")
  aws_main_region    = coalesce(get_env("AWS_MAIN_REGION", ""), "ap-south-1")
  terraform_role_arn = get_env("TERRAFORM_ROLE_ARN", "")

  # 대역
  #   10.0.0.0/13   기본 VPC (vpc/vpc_main.hcl)
  #   10.64.0.0/16  VPN 노드 VPC, 10.65.0.0/16 터널 (vpn.pool)
  # 172.16/12, 192.168/16, 100.64/10 은
  # 클라이언트 LAN / 통신사와 겹치기 쉬워 안 씀

  vpn = {
    # 리전이 있으면 네트워크 (VPC / 서브넷 / SG, 무료), egress.enabled = true 면 노드까지.
    # 리전을 지우면 apply 때 둘 다 삭제. opt-in 리전 (하이데라바드 등) 은 apply 가 계정에서 켠다
    # egress 에서 vpn.node 의 instance_type / ami_ssm_parameter 를 덮어쓸 수 있다
    regions = {
      "ap-south-1" = { egress = { enabled = true } } # 인도 - 뭄바이
      # "ap-northeast-1" = { egress = { enabled = true, instance_type = "t3.nano", ami_ssm_parameter = ".../amd64/..." } } # 일본 - 도쿄
    }

    # 리전마다 com.hcl number 번째 /24
    pool = {
      vpc    = "10.64.0.0/16"
      tunnel = "10.65.0.0/16"
    }

    wireguard = {
      port = 51820
      # null 이면 노드 VPC DNS (.2). 클라이언트 LAN 이 같은 대역이면 질의가 LAN 으로 빠져 실패한다
      client_dns = "1.1.1.1"
    }

    node = {
      # AMI 아키텍처와 맞춘다 (t4g = arm64)
      instance_type     = "t4g.nano"
      ami_ssm_parameter = "/aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id"

      # 과금이라 기본 끔
      cloudwatch_enabled             = false
      cloudwatch_logs_retention_days = 1

      # 노드 / DNS 를 plan / apply 에서 건너뛴다 (로컬용)
      # 있는 노드는 지우지 않는다
      skip = lower(get_env("VPN_NODE_SKIP", "false")) == "true"

      # Cloudflare zone 또는 그 하위. 비우면 DNS 안 씀
      # cloudflare 유닛은 같은 환경 변수를 직접 읽는다
      domain = trimspace(get_env("VPN_NODE_DOMAIN", ""))
    }
  }

  budget = {
    period    = "DAILY"
    limit_usd = "0.01"
    email     = get_env("BUDGET_EMAIL", "")
  }

  # units/aws/region.hcl 도 읽는다
  # 바꾸면 lock 파일 재생성
  aws_provider_version = "6.69.1"

  name_prefix            = "${local.prefix}-${local.env}"
  main_region_short_code = local.com.aws_regions[local.aws_main_region].short_code
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
provider "aws" {
  region              = "${local.aws_main_region}"
  allowed_account_ids = ["${local.aws_account_id}"]
%{if local.terraform_role_arn != ""~}
  assume_role {
    role_arn = "${local.terraform_role_arn}"
  }
%{endif~}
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

generate "versions" {
  path      = "versions.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "${local.aws_provider_version}"
    }
  }
}
EOF
}
