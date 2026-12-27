locals {
  # octet: 그 리전 VPN 대역의 세 번째 옥텟
  #   env.hcl vpn.vpc_cidr / tunnel_cidr 을 /24 로 나눈 octet 번째를 쓴다
  #   기본값이면 VPC 10.64.<octet>.0/24, 터널 10.65.<octet>.0/24
  # 지역 그룹(0 부터) x 10 + 리전 끝자리. 255 까지, 겹치면 안 된다
  # 바꾸면 그 리전 VPC 교체 + 터널 주소 변경
  aws_regions = {
    "ap-east-1"      = { short_code = "ape1", octet = 1 }   # 홍콩 - 홍콩
    "ap-east-2"      = { short_code = "ape2", octet = 2 }   # 대만 - 타이베이
    "ap-northeast-1" = { short_code = "apne1", octet = 11 } # 일본 - 도쿄
    "ap-northeast-2" = { short_code = "apne2", octet = 12 } # 한국 - 서울
    "ap-northeast-3" = { short_code = "apne3", octet = 13 } # 일본 - 오사카
    "ap-south-1"     = { short_code = "aps1", octet = 21 }  # 인도 - 뭄바이
    "ap-south-2"     = { short_code = "aps2", octet = 22 }  # 인도 - 하이데라바드
    "ap-southeast-1" = { short_code = "apse1", octet = 31 } # 싱가포르 - 싱가포르
    "ap-southeast-2" = { short_code = "apse2", octet = 32 } # 호주 - 시드니
    "ap-southeast-3" = { short_code = "apse3", octet = 33 } # 인도네시아 - 자카르타
    "ap-southeast-4" = { short_code = "apse4", octet = 34 } # 호주 - 멜버른
    "ap-southeast-5" = { short_code = "apse5", octet = 35 } # 말레이시아 - 쿠알라룸푸르
    "ap-southeast-6" = { short_code = "apse6", octet = 36 } # 뉴질랜드 - 오클랜드
    "ap-southeast-7" = { short_code = "apse7", octet = 37 } # 태국 - 방콕
    "eu-central-1"   = { short_code = "euc1", octet = 41 }  # 독일 - 프랑크푸르트
    "eu-central-2"   = { short_code = "euc2", octet = 42 }  # 스위스 - 취리히
    "eu-north-1"     = { short_code = "eun1", octet = 51 }  # 스웨덴 - 스톡홀름
    "eu-south-1"     = { short_code = "eus1", octet = 61 }  # 이탈리아 - 밀라노
    "eu-south-2"     = { short_code = "eus2", octet = 62 }  # 스페인 - 아라곤
    "eu-west-1"      = { short_code = "euw1", octet = 71 }  # 아일랜드 - 더블린
    "eu-west-2"      = { short_code = "euw2", octet = 72 }  # 영국 - 런던
    "eu-west-3"      = { short_code = "euw3", octet = 73 }  # 프랑스 - 파리
    "af-south-1"     = { short_code = "afs1", octet = 81 }  # 남아공 - 케이프타운
    "il-central-1"   = { short_code = "ilc1", octet = 91 }  # 이스라엘 - 텔아비브
    "me-central-1"   = { short_code = "mec1", octet = 101 } # UAE - 아부다비
    "me-south-1"     = { short_code = "mes1", octet = 111 } # 바레인 - 마나마
    "ca-central-1"   = { short_code = "cac1", octet = 121 } # 캐나다 - 몬트리올
    "ca-west-1"      = { short_code = "caw1", octet = 131 } # 캐나다 - 캘거리
    "mx-central-1"   = { short_code = "mxc1", octet = 141 } # 멕시코 - 케레타로
    "sa-east-1"      = { short_code = "sae1", octet = 151 } # 브라질 - 상파울루
    "sa-west-1"      = { short_code = "saw1", octet = 161 } # 칠레 - 산티아고
    "us-east-1"      = { short_code = "use1", octet = 171 } # 미국 - 버지니아 북부
    "us-east-2"      = { short_code = "use2", octet = 172 } # 미국 - 오하이오
    "us-west-1"      = { short_code = "usw1", octet = 181 } # 미국 - 캘리포니아 북부
    "us-west-2"      = { short_code = "usw2", octet = 182 } # 미국 - 오레곤
  }
}
