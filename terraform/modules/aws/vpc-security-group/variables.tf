variable "security_groups" {
  description = "보안 그룹. key = 논리 이름. 규칙의 ip_protocol = \"-1\" 이면 from_port/to_port 생략, name 은 규칙의 Name 태그"
  type = map(object({
    name        = string
    description = optional(string, "Managed by Terraform")
    vpc_id      = string

    ingress_rules = optional(list(object({
      name        = optional(string)
      description = optional(string)
      ip_protocol = string
      from_port   = optional(number)
      to_port     = optional(number)
      cidr_ipv4   = string
    })), [])

    egress_rules = optional(list(object({
      name        = optional(string)
      description = optional(string)
      ip_protocol = string
      from_port   = optional(number)
      to_port     = optional(number)
      cidr_ipv4   = string
    })), [])

    tags = optional(map(string), {})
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
