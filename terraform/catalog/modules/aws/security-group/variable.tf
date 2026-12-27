variable "enabled" {
  description = "false 면 아무것도 만들지 않는다 (있던 것은 apply 때 삭제)"
  type        = bool
  default     = true
  nullable    = false
}

variable "name" {
  description = "SG 이름과 Name 태그"
  type        = string
}

variable "description" {
  type    = string
  default = null
}

variable "vpc_id" {
  type = string
}

variable "ingress_rules" {
  description = "key = 규칙 이름. Name 태그를 비우면 <name>-<key>. ip_protocol = \"-1\" 이면 포트를 비운다"
  type = map(object({
    ip_protocol = string
    from_port   = optional(number)
    to_port     = optional(number)
    cidr_ipv4   = optional(string)
    cidr_ipv6   = optional(string)
    description = optional(string)
    name        = optional(string)
  }))
  default  = {}
  nullable = false
}

variable "egress_rules" {
  description = "ingress_rules 와 같은 모양"
  type = map(object({
    ip_protocol = string
    from_port   = optional(number)
    to_port     = optional(number)
    cidr_ipv4   = optional(string)
    cidr_ipv6   = optional(string)
    description = optional(string)
    name        = optional(string)
  }))
  default  = {}
  nullable = false
}

variable "tags" {
  type     = map(string)
  default  = {}
  nullable = false
}
