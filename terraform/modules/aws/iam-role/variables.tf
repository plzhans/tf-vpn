variable "name" {
  description = "IAM 역할 이름"
  type        = string
}

variable "description" {
  description = "IAM 역할 설명"
  type        = string
  default     = null
}

variable "assume_role_services" {
  description = "역할을 assume 할 AWS 서비스 (예: ec2.amazonaws.com)"
  type        = list(string)
}

variable "managed_policy_arns" {
  description = "붙일 관리형 정책 ARN"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
