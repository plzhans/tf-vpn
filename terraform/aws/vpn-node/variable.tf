variable "nodes" {
  description = "VPN 노드 설정 (vpn_node.hcl). 리전 → { name_prefix, network, instance }"
  type = map(object({
    name_prefix      = string
    parameter_region = string
    parameter_prefix = string
    network = object({
      create      = optional(bool, false)
      vpc_id      = optional(string) # 기존 VPC (subnet_id 없이 주면 여기에 서브넷 + 라우트 테이블 생성)
      subnet_id   = optional(string) # 기존 퍼블릭 서브넷 (vpc_id 와 같이 주면 서브넷의 VPC 와 같아야 함)
      vpc_cidr    = optional(string) # 새로 만들 VPC 대역 (create)
      subnet_cidr = optional(string) # 새로 만들 서브넷 대역 (create 또는 vpc_id)
      az          = optional(string) # 새로 만들 서브넷의 가용영역 (예: ap-south-1a)
    })
    instance = object({
      instance_type           = string
      ami_ssm_parameter       = string # AMI ID 를 담은 SSM 파라미터 (아키텍처가 instance_type 과 맞아야 함)
      wireguard_ingress_cidrs = optional(list(string), ["0.0.0.0/0"])
      cloudwatch_agent = optional(object({
        enabled            = optional(bool, false)
        log_group_name     = optional(string)
        log_retention_days = optional(number, 7)
      }), {})
      wireguard = object({
        port        = number
        tunnel_cidr = string
        client_dns  = optional(string) # null = VPC 의 AWS DNS (VPC 대역 .2)
      })
    })
  }))
}
