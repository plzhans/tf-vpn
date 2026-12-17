variable "security_groups" {
  description = "보안 그룹 설정 (sg_*.hcl). key = 논리 이름"
  type = map(object({
    name        = string
    description = optional(string)
    vpc_id      = string
    ingress_rules = optional(list(object({
      description = optional(string)
      ip_protocol = string
      from_port   = optional(number)
      to_port     = optional(number)
      cidr_ipv4   = string
    })))
    egress_rules = optional(list(object({
      description = optional(string)
      ip_protocol = string
      from_port   = optional(number)
      to_port     = optional(number)
      cidr_ipv4   = string
    })))
    tags = optional(map(string))
  }))
}
