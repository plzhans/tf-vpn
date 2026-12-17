# ---------------------------------------------------------
# 전체 공통 설정 (환경과 무관한 것만)
#   - 공통 상수 (리전 코드 등)
#   - terraform.source (유닛 실행 경로)
#   - 각 유닛은 include "com_vars" 로 이 파일을 가져간다
#   - 다른 파일을 읽지 않는다. 환경 값(계정, 리전, prefix)과 그 값이 필요한 설정
#     (remote state, provider, 리전별 모듈 생성)은 각 env.hcl (예: aws/env.hcl) 이 이 파일을 읽어서 한다
#     참조 방향: env.hcl → com.hcl (한쪽으로만)
# ---------------------------------------------------------
locals {
  # AWS 리전 → 리전 코드 (provider alias, state 버킷 이름)
  # 기본 활성 리전 전체. opt-in 리전(홍콩, 자카르타 등)은 계정에서 활성화한 뒤 한 줄 더한다
  aws_region_codes = {
    "us-east-1"      = "use1"  # 버지니아 북부
    "us-east-2"      = "use2"  # 오하이오
    "us-west-1"      = "usw1"  # 캘리포니아 북부
    "us-west-2"      = "usw2"  # 오레곤
    "ca-central-1"   = "cac1"  # 캐나다 중부
    "sa-east-1"      = "sae1"  # 상파울루
    "eu-central-1"   = "euc1"  # 프랑크푸르트
    "eu-west-1"      = "euw1"  # 아일랜드
    "eu-west-2"      = "euw2"  # 런던
    "eu-west-3"      = "euw3"  # 파리
    "eu-north-1"     = "eun1"  # 스톡홀름
    "ap-south-1"     = "aps1"  # 뭄바이
    "ap-northeast-1" = "apne1" # 도쿄
    "ap-northeast-2" = "apne2" # 서울
    "ap-northeast-3" = "apne3" # 오사카
    "ap-southeast-1" = "apse1" # 싱가포르
    "ap-southeast-2" = "apse2" # 시드니
  }
}

# terraform/ 를 통째로 캐시에 복사하고 각 유닛 경로(예: aws/vpn-node)에서 실행한다
#   → 유닛의 상대 경로 모듈(../../modules/...) 이 캐시 안에서도 유지됨
terraform {
  source = "${get_parent_terragrunt_dir()}//${path_relative_to_include()}"
}
