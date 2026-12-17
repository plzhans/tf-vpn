variable "instances" {
  description = "WireGuard 서버. key = 논리 이름 (리소스 이름에 들어간다)"
  type = map(object({
    name_prefix = string # 리소스 이름 접두사 (예: hvpn → hvpn-sg-<key>)

    vpc_id    = string # 보안 그룹을 만들 VPC
    vpc_cidr  = string # VPC 대역 (client_dns 가 null 이면 이 대역의 .2 = AWS DNS)
    subnet_id = string # 인스턴스를 띄울 퍼블릭 서브넷

    instance_type           = string
    ami_ssm_parameter       = string                                # AMI ID 를 담은 SSM 파라미터 (아키텍처가 instance_type 과 맞아야 함)
    wireguard_ingress_cidrs = optional(list(string), ["0.0.0.0/0"]) # WireGuard(UDP) 접속 허용 대역

    # CloudWatch Agent (지표: 메모리, 디스크 / 로그: user-data, wg-sync). 기본 끔
    cloudwatch_agent = optional(object({
      enabled            = optional(bool, false)
      log_group_name     = optional(string)    # 로그 그룹 (노드 리전에 만든다. 켜면 필수, 노드마다 달라야 함)
      log_retention_days = optional(number, 7) # 로그 보관 기간 (일)
    }), {})

    # WireGuard 서버 설정 (userdata 템플릿 변수)
    wireguard = object({
      port        = number
      tunnel_cidr = string
      client_dns  = optional(string) # null = VPC 의 AWS DNS (VPC 대역 .2)
    })

    parameter_prefix = string # WireGuard 키 경로 (예: /hvpn/prod/wireguard). server/*, clients/*
    parameter_region = string # Parameter Store 리전 (기본 리전. 모든 노드가 같은 곳을 본다)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for i in var.instances : !i.cloudwatch_agent.enabled || i.cloudwatch_agent.log_group_name != null])
    error_message = "cloudwatch_agent.enabled = true 면 cloudwatch_agent.log_group_name 이 필요하다."
  }
}

variable "tags" {
  description = "추가 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
