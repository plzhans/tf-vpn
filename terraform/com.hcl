locals {
  # number = 지역 그룹 x 10 + 리전 끝자리. 주소 세 번째 옥텟이 되어 255 까지
  # 바꾸면 그 리전 VPC 교체 + 터널 주소 변경
  aws_regions = {
    "ap-east-1"      = { short_code = "ape1", number = 11 }  # 홍콩 - 홍콩
    "ap-east-2"      = { short_code = "ape2", number = 12 }  # 대만 - 타이베이
    "ap-northeast-1" = { short_code = "apne1", number = 21 } # 일본 - 도쿄
    "ap-northeast-2" = { short_code = "apne2", number = 22 } # 한국 - 서울
    "ap-northeast-3" = { short_code = "apne3", number = 23 } # 일본 - 오사카
    "ap-south-1"     = { short_code = "aps1", number = 31 }  # 인도 - 뭄바이
    "ap-south-2"     = { short_code = "aps2", number = 32 }  # 인도 - 하이데라바드
    "ap-southeast-1" = { short_code = "apse1", number = 41 } # 싱가포르 - 싱가포르
    "ap-southeast-2" = { short_code = "apse2", number = 42 } # 호주 - 시드니
    "ap-southeast-3" = { short_code = "apse3", number = 43 } # 인도네시아 - 자카르타
    "ap-southeast-4" = { short_code = "apse4", number = 44 } # 호주 - 멜버른
    "ap-southeast-5" = { short_code = "apse5", number = 45 } # 말레이시아 - 쿠알라룸푸르
    "ap-southeast-6" = { short_code = "apse6", number = 46 } # 뉴질랜드 - 오클랜드
    "ap-southeast-7" = { short_code = "apse7", number = 47 } # 태국 - 방콕
    "eu-central-1"   = { short_code = "euc1", number = 51 }  # 독일 - 프랑크푸르트
    "eu-central-2"   = { short_code = "euc2", number = 52 }  # 스위스 - 취리히
    "eu-north-1"     = { short_code = "eun1", number = 61 }  # 스웨덴 - 스톡홀름
    "eu-south-1"     = { short_code = "eus1", number = 71 }  # 이탈리아 - 밀라노
    "eu-south-2"     = { short_code = "eus2", number = 72 }  # 스페인 - 아라곤
    "eu-west-1"      = { short_code = "euw1", number = 81 }  # 아일랜드 - 더블린
    "eu-west-2"      = { short_code = "euw2", number = 82 }  # 영국 - 런던
    "eu-west-3"      = { short_code = "euw3", number = 83 }  # 프랑스 - 파리
    "af-south-1"     = { short_code = "afs1", number = 91 }  # 남아공 - 케이프타운
    "il-central-1"   = { short_code = "ilc1", number = 101 } # 이스라엘 - 텔아비브
    "me-central-1"   = { short_code = "mec1", number = 111 } # UAE - 아부다비
    "me-south-1"     = { short_code = "mes1", number = 121 } # 바레인 - 마나마
    "ca-central-1"   = { short_code = "cac1", number = 131 } # 캐나다 - 몬트리올
    "ca-west-1"      = { short_code = "caw1", number = 141 } # 캐나다 - 캘거리
    "mx-central-1"   = { short_code = "mxc1", number = 151 } # 멕시코 - 케레타로
    "sa-east-1"      = { short_code = "sae1", number = 161 } # 브라질 - 상파울루
    "sa-west-1"      = { short_code = "saw1", number = 171 } # 칠레 - 산티아고
    "us-east-1"      = { short_code = "use1", number = 181 } # 미국 - 버지니아 북부
    "us-east-2"      = { short_code = "use2", number = 182 } # 미국 - 오하이오
    "us-west-1"      = { short_code = "usw1", number = 191 } # 미국 - 캘리포니아 북부
    "us-west-2"      = { short_code = "usw2", number = 192 } # 미국 - 오레곤
  }

  # PREFIX / ENV 를 바꾸면 버킷이 바뀌어 기존 state 를 못 찾는다
  # (STATE_BUCKET 으로 고정)
  aws_account_id = get_env("AWS_ACCOUNT_ID")
  prefix         = coalesce(get_env("PREFIX", ""), "HVPN")
  env            = coalesce(get_env("ENV", ""), "PRD")
  # AWS_MAIN_REGION 과 따로: 메인 리전을 바꿔도 버킷 유지
  state_region = coalesce(get_env("STATE_REGION", ""), "ap-northeast-2")
  state_bucket = coalesce(get_env("STATE_BUCKET", ""), lower("${local.prefix}-${local.env}-tfstate-${local.aws_account_id}-${local.aws_regions[local.state_region].short_code}"))

  terraform_role_arn = get_env("TERRAFORM_ROLE_ARN", "")
  assume_role        = merge([for arn in [local.terraform_role_arn] : { assume_role = { role_arn = arn } } if arn != ""]...)
}

remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = merge({
    bucket = local.state_bucket
    # 스택이 만든 리전 유닛도 예전 regions/<리전> 폴더 시절 state 를 그대로 쓴다
    key    = "${replace(path_relative_to_include("com_vars"), "/.terragrunt-stack", "/regions")}/terraform.tfstate"
    region = local.state_region

    encrypt      = true
    use_lockfile = true

    # terragrunt 가 만드는 버킷이라 default_tags 가 안 붙는다
    disable_bucket_update = false
    s3_bucket_tags = {
      ManagedByTerraform = "True"
    }
  }, local.assume_role)
}
