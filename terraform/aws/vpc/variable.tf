variable "vpcs" {
  description = "VPC 설정 (vpc_*.hcl). key = 논리 이름"
  type = map(object({
    name                          = string
    cidr                          = string
    enable_dns_support            = optional(bool)
    enable_dns_hostnames          = optional(bool)
    manage_default_security_group = optional(bool)
    tags                          = optional(map(string))
  }))
}
