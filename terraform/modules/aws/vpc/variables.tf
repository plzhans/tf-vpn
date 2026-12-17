variable "vpcs" {
  description = "VPC. key = 논리 이름"
  type = map(object({
    name                          = string # Name 태그
    cidr                          = string
    enable_dns_support            = optional(bool, true)
    enable_dns_hostnames          = optional(bool, true)
    manage_default_security_group = optional(bool, true) # VPC 기본 SG 의 규칙을 모두 제거
    tags                          = optional(map(string), {})
  }))
  default  = {}
  nullable = false
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
