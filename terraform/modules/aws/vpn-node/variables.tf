variable "nodes" {
  description = "VPN 노드. key = 논리 이름 (리소스 이름에 들어간다. 예: wireguard → hvpn-ec2-wireguard-<리전>)"
  type = map(object({
    name_prefix      = string # 리소스 이름 접두사 (예: hvpn)
    parameter_prefix = string # WireGuard 키를 보관하는 SSM Parameter Store 경로 (예: /hvpn/prod/wireguard)
    parameter_region = string # WireGuard 키를 보관하는 SSM Parameter Store 리전 (기본 리전)

    # 네트워크 (network/ 모듈). create / vpc_id / subnet_id 검사는 network 모듈에서 한다
    network = object({
      create      = optional(bool, false) # true 면 새로 만든다
      vpc_id      = optional(string)      # 기존 VPC (subnet_id 없이 주면 여기에 서브넷 + 라우트 테이블 생성)
      subnet_id   = optional(string)      # 기존 퍼블릭 서브넷 (vpc_id 와 같이 주면 서브넷의 VPC 와 같아야 함)
      vpc_cidr    = optional(string)      # 새로 만들 VPC 대역 (create)
      subnet_cidr = optional(string)      # 새로 만들 서브넷 대역 (create 또는 vpc_id)
      az          = optional(string)      # 새로 만들 서브넷의 가용영역 (예: ap-south-1a)
    })

    # 인스턴스 (instance/ 모듈)
    instance = object({
      instance_type           = string
      ami_ssm_parameter       = string # AMI ID 를 담은 SSM 파라미터 (아키텍처가 instance_type 과 맞아야 함)
      wireguard_ingress_cidrs = optional(list(string), ["0.0.0.0/0"])
      # CloudWatch Agent (지표: 메모리, 디스크 / 로그: user-data, wg-sync). 기본 끔
      cloudwatch_agent = optional(object({
        enabled            = optional(bool, false)
        log_group_name     = optional(string)    # 로그 그룹 (노드 리전에 만든다. 켜면 필수, 노드마다 달라야 함)
        log_retention_days = optional(number, 7) # 로그 보관 기간 (일)
      }), {})
      wireguard = object({
        port        = number
        tunnel_cidr = string
        client_dns  = optional(string) # null = VPC 의 AWS DNS (VPC 대역 .2)
      })
    })
  }))
  default  = {}
  nullable = false
}

variable "tags" {
  description = "추가 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
