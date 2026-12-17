# ---------------------------------------------------------
# AWS 환경 설정
#   - 이 폴더(aws/) 아래 모든 유닛이 include "env_vars" 로 가져간다
#   - 다른 인프라(gcp, azure 등)는 terraform/<cloud>/env.hcl 을 따로 둔다
#   - 유닛별 설정은 각 유닛 폴더의 <서비스>_<이름>.hcl (예: vpn-node/vpn_node.hcl)
#   - com.hcl 의 공통 상수(리전 코드)를 읽는다. com.hcl 은 이 파일을 읽지 않는다 (env.hcl → com.hcl 한쪽으로만)
#   - remote state, provider, 리전별 모듈 생성(main.tftpl / outputs.tftpl) 도 이 파일에서 한다
#
# 멀티 리전
#   - AWS_REGION  : 기본 리전. state 버킷, WireGuard 키(SSM Parameter Store) 가 여기에 있다
#   - vpn_regions : VPN 노드를 만들 리전 표 (이 파일). 리전마다 네트워크 / 터널 대역을 고정한다
#   - 리전 → 리전 코드 표는 com.hcl 의 aws_region_codes
# ---------------------------------------------------------
locals {
  # 공통 상수 (com.hcl). env.hcl → com.hcl 한쪽으로만 읽는다
  com = read_terragrunt_config(find_in_parent_folders("com.hcl")).locals

  project = "vpn"
  # 루트 .env 의 ENVIRONMENT 에서 읽는다 (없거나 비어 있으면 prod)
  env = coalesce(get_env("ENVIRONMENT", ""), "prod")

  # 리소스 이름 프리픽스 (예: hans-vpc-vpn, hans-ec2-wireguard)
  # 루트 .env 의 RESOURCE_PREFIX 에서 읽는다 (없거나 비어 있으면 hvpn)
  prefix = coalesce(get_env("RESOURCE_PREFIX", ""), "hvpn")

  # 배포 대상 계정 (provider 가 이 계정이 아니면 실패, state 버킷 이름에도 사용)
  # 루트 .env 의 AWS_ACCOUNT_ID 에서 읽는다 (없으면 에러)
  aws_account_id = get_env("AWS_ACCOUNT_ID")

  # 기본 리전 (state 버킷, WireGuard 키). 루트 .env 의 AWS_REGION (없으면 ap-south-1 인도 뭄바이)
  # com.hcl 의 aws_region_codes 에 있어야 한다
  aws_region = coalesce(get_env("AWS_REGION", ""), "ap-south-1")

  # VPN 노드를 만들 리전 (리전 → 설정). 리전마다 대역을 고정해 두면 리전끼리 겹치지 않는다
  #   블록이 있으면 그 리전에 노드를 만들고, 블록을 지우면 다음 apply 에서 그 리전의 노드를 지운다
  #   network   : 새로 만들 vpc_cidr 또는 기존 vpc_id / subnet_id (지정이 없거나 섞이면 plan 에서 에러)
  #     vpc_cidr             : vpc, subnet, igw, rtb 를 새로 만든다 (subnet_cidr 도 지정)
  #     vpc_id 만            : 기존 VPC 에 서브넷 + 라우트 테이블을 만든다 (IGW 가 붙어 있어야 함, subnet_cidr 는 VPC 안의 빈 대역)
  #     subnet_id (+ vpc_id) : 기존 퍼블릭 서브넷을 그대로 쓴다. vpc_id 를 같이 쓰면 서브넷의 VPC 와 같아야 한다
  #     az_suffix            : 새 서브넷 가용영역 = <리전><az_suffix> (생략하면 a)
  #   tunnel_cidr : WireGuard 내부 대역 (서버 = .1, 클라이언트 = clients 파라미터의 host)
  #   리전 이름 → 코드 표는 com.hcl 의 aws_region_codes
  vpn_regions = {
    "ap-south-1" = { # 인도 뭄바이
      network     = { vpc_cidr = "10.10.0.0/16", subnet_cidr = "10.10.0.0/24" }
      tunnel_cidr = "10.8.0.0/24"
    }
    # "ap-northeast-1" = { # 일본 도쿄
    #   network     = { vpc_cidr = "10.11.0.0/16", subnet_cidr = "10.11.0.0/24" }
    #   tunnel_cidr = "10.8.1.0/24"
    # }
    # "ap-northeast-2" = { # 서울 (기존 VPC 사용 예)
    #   network     = { vpc_id = "vpc-0123456789abcdef0", subnet_cidr = "172.31.200.0/24" }
    #   tunnel_cidr = "10.8.2.0/24"
    # }
  }

  # WireGuard 키 보관 경로 (기본 리전의 SSM Parameter Store): /<prefix>/<env>/wireguard
  #   server/private-key  SecureString  서버 개인키 (모든 리전 공용)
  #   server/public-key   String        서버 공개키
  #   clients/<기기이름>   String        {"public_key":"...","host":10}  (기기이름: 영문, 숫자, _ . -)
  wireguard_parameter_prefix = "/${local.prefix}/${local.env}/wireguard"

  # WireGuard 서버 공통 설정 (모든 리전 동일. 서버 userdata 와 보안 그룹이 쓴다)
  wireguard_server = {
    port       = 51820 # UDP 포트 (보안 그룹도 이 값으로 연다)
    client_dns = null  # 클라이언트 DNS. null = 노드 VPC 의 AWS DNS (VPC 대역 .2, 무료, AWS 밖으로 안 나감)
  }

  # ---- 이하 com.hcl 의 공통 상수로 계산 ----
  # 기본 리전 코드 / VPN 리전 코드. com.hcl 의 aws_region_codes 에 없는 리전이면 여기서 에러
  aws_region_code = local.com.aws_region_codes[local.aws_region]
  # VPN 노드를 만들 리전 (vpn_regions 표) / provider 를 만들 리전 (com.hcl 의 모든 리전)
  vpn_region_codes      = { for r, v in local.vpn_regions : r => local.com.aws_region_codes[r] }
  provider_region_codes = local.com.aws_region_codes

  default_tags = <<EOT
  default_tags {
    tags = {
      Project            = "${local.project}"
      Environment        = "${local.env}"
      ManagedByTerraform = "True"
    }
  }
EOT

  # terraform state 버킷: 기본 리전(AWS_REGION) 에 하나. 모든 VPN 리전의 state 가 여기에 들어간다
  # (S3 버킷 이름은 전역 유일해야 해서 계정 ID 포함)
  #   예) hvpn-tfstate-123456789012-apne2
  state_bucket = "${local.prefix}-tfstate-${local.aws_account_id}-${local.aws_region_code}"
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

# ---------------------------------------------------------
# Terraform Remote State
# ---------------------------------------------------------
remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket = local.state_bucket
    # key 는 terraform/ 기준 경로 (예: aws/vpn-node/terraform.tfstate. 앞은 이 파일이 있는 클라우드 폴더)
    key    = "${basename(get_parent_terragrunt_dir("env_vars"))}/${path_relative_to_include("env_vars")}/terraform.tfstate"
    region = local.aws_region

    encrypt      = true
    use_lockfile = true

    # 버킷이 없으면 terragrunt 가 생성 (terraform 이 만들지 않아 provider default_tags 가 붙지 않으므로 직접 지정)
    disable_bucket_update = false
    s3_bucket_tags = {
      ManagedByTerraform = "True"
    }
  }
}

# ---------------------------------------------------------
# 멀티 리전 (AWS)
#   - 기본 provider (기본 리전 AWS_REGION) + 리전별 alias (aws.<리전코드>)
#   - alias 는 com.hcl 의 모든 리전에 미리 만든다
#     vpn_regions 표에서 블록을 지우면 모듈은 없어지고 provider 는 남아서, apply 때 그 리전의 노드가 지워진다
#     쓰지 않는 provider 는 Terraform 이 실행하지 않는다 (API 호출 없음, 플러그인도 하나)
#   - 리전별 유닛은 main.tftpl 을 vpn_regions 의 리전마다 렌더링해 모듈 블록을 만든다
#     (Terraform 은 for_each 모듈에 리전마다 다른 provider 를 줄 수 없어서 블록을 리전 수만큼 만든다)
# ---------------------------------------------------------
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"

  contents = join("\n", concat(
    [<<EOF
provider "aws" {
  region              = "${local.aws_region}"
  allowed_account_ids = ["${local.aws_account_id}"]
${local.default_tags}
}
EOF
    ],
    [for region, code in local.provider_region_codes : <<EOF
provider "aws" {
  alias               = "${code}"
  region              = "${region}"
  allowed_account_ids = ["${local.aws_account_id}"]
${local.default_tags}
}
EOF
    ],
  ))
}

# 리전별 유닛: main.tftpl 을 vpn_regions 의 리전마다 렌더링해 main.tf 로 (template 변수: region, vpn_region_code)
generate "main" {
  path      = "main.tf"
  if_exists = "overwrite_terragrunt"
  disable   = !fileexists("${get_terragrunt_dir()}/main.tftpl")

  contents = fileexists("${get_terragrunt_dir()}/main.tftpl") ? join("\n", [
    for region, code in local.vpn_region_codes :
    templatefile("${get_terragrunt_dir()}/main.tftpl", { region = region, vpn_region_code = code })
  ]) : ""
}

# 리전별 유닛의 output: 리전 → 결과 map 으로 묶는다 (template 변수: vpn_regions = { 리전 = 코드 })
generate "region_outputs" {
  path      = "outputs.tf"
  if_exists = "overwrite_terragrunt"
  disable   = !fileexists("${get_terragrunt_dir()}/outputs.tftpl")

  contents = fileexists("${get_terragrunt_dir()}/outputs.tftpl") ? templatefile(
    "${get_terragrunt_dir()}/outputs.tftpl", { vpn_regions = local.vpn_region_codes }
  ) : ""
}
