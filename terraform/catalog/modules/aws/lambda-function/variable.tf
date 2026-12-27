variable "enabled" {
  description = "false 면 아무것도 만들지 않는다 (있던 것은 apply 때 삭제)"
  type        = bool
  default     = true
  nullable    = false
}

variable "function_name" {
  type = string
}

variable "description" {
  type    = string
  default = null
}

variable "handler" {
  type     = string
  default  = "handler.handler"
  nullable = false
}

variable "runtime" {
  description = "zip 을 빌드한 런타임과 같게"
  type        = string
  default     = "python3.13"
  nullable    = false
}

variable "architecture" {
  description = "arm64 / x86_64 (zip 을 빌드한 플랫폼과 같게)"
  type        = string
  default     = "arm64"
  nullable    = false

  validation {
    condition     = contains(["arm64", "x86_64"], var.architecture)
    error_message = "arm64 또는 x86_64."
  }
}

variable "filename" {
  description = "로컬 zip 경로. s3_bucket / s3_key 와 둘 중 하나"
  type        = string
  default     = null
}

variable "s3_bucket" {
  type    = string
  default = null
}

variable "s3_key" {
  type    = string
  default = null
}

variable "source_code_hash" {
  description = "zip 의 base64 sha256. 바뀌면 코드를 다시 올린다 (null 이면 비교 안 함)"
  type        = string
  default     = null
}

variable "memory_size" {
  description = "메모리 (MB)"
  type        = number
  default     = 128
  nullable    = false
}

variable "timeout" {
  description = "제한 시간 (초)"
  type        = number
  default     = 15
  nullable    = false
}

variable "environment_variables" {
  type     = map(string)
  default  = {}
  nullable = false
}

variable "role_arn" {
  description = "실행 역할. null 이면 모듈이 만든다"
  type        = string
  default     = null
}

variable "role_name" {
  description = "만드는 역할 이름. 비우면 <function_name>-role"
  type        = string
  default     = null
}

variable "role_description" {
  type    = string
  default = null
}

variable "policy_name" {
  description = "만드는 역할의 인라인 정책 이름. 비우면 <function_name>-inline"
  type        = string
  default     = null
}

variable "policy_statements" {
  description = "만드는 역할에 붙일 권한 (Allow). 자기 로그 그룹 쓰기는 모듈이 더한다"
  type = list(object({
    sid       = optional(string)
    actions   = list(string)
    resources = list(string)
  }))
  default  = []
  nullable = false
}

variable "subnet_ids" {
  description = "비우면 VPC 연결 없음"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "security_group_ids" {
  type     = list(string)
  default  = []
  nullable = false
}

variable "create_log_group" {
  description = "false 면 로그 그룹을 만들지 않는다 (log_group_name 의 기존 그룹에 쓴다)"
  type        = bool
  default     = true
  nullable    = false
}

variable "log_group_name" {
  description = "비우면 /aws/lambda/<function_name>"
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "로그 보관 일수 (CloudWatch 최소 1)"
  type        = number
  default     = 1
  nullable    = false
}

variable "log_kms_key_arn" {
  description = "로그 그룹을 암호화할 KMS 키. 비우면 AWS 관리 키"
  type        = string
  default     = null
}

variable "log_format" {
  description = "Text / JSON"
  type        = string
  default     = "Text"
  nullable    = false
}

variable "tracing_mode" {
  description = "X-Ray. PassThrough = 끔, Active = 켬 (X-Ray 쓰기 권한은 policy_statements 로)"
  type        = string
  default     = "PassThrough"
  nullable    = false
}

variable "tags" {
  description = "모든 리소스에 붙일 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
