variable "name" {
  description = "보안 그룹 이름"
  type        = string
}

variable "description" {
  description = "보안 그룹 설명"
  type        = string
  default     = "Managed by Terraform"
  nullable    = false
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "ingress_rules" {
  description = "인바운드 규칙. ip_protocol = \"-1\" 이면 from_port/to_port 생략"
  type = list(object({
    description = optional(string)
    ip_protocol = string
    from_port   = optional(number)
    to_port     = optional(number)
    cidr_ipv4   = string
  }))
  default  = []
  nullable = false
}

variable "egress_rules" {
  description = "아웃바운드 규칙. ip_protocol = \"-1\" 이면 from_port/to_port 생략"
  type = list(object({
    description = optional(string)
    ip_protocol = string
    from_port   = optional(number)
    to_port     = optional(number)
    cidr_ipv4   = string
  }))
  default  = []
  nullable = false
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
