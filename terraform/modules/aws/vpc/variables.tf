variable "name" {
  description = "VPC 이름 (Name 태그)"
  type        = string
}

variable "cidr" {
  description = "VPC CIDR"
  type        = string
}

variable "enable_dns_support" {
  description = "VPC DNS 지원"
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_dns_hostnames" {
  description = "VPC DNS 호스트네임"
  type        = bool
  default     = true
  nullable    = false
}

variable "manage_default_security_group" {
  description = "VPC 기본 SG 의 규칙을 모두 제거"
  type        = bool
  default     = true
  nullable    = false
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
