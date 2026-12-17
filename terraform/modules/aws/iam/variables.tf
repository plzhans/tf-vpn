variable "roles" {
  description = "IAM 역할. key = 논리 이름"
  type = map(object({
    name                 = string
    description          = optional(string)
    assume_role_services = list(string)               # 예: ["ec2.amazonaws.com"]
    managed_policy_arns  = optional(list(string), []) # 붙일 관리형 정책 ARN
    inline_policies      = optional(map(string), {})  # 인라인 정책 (이름 → 정책 JSON)
    tags                 = optional(map(string), {})
  }))
  default  = {}
  nullable = false
}

variable "instance_profiles" {
  description = "Instance profile. key = 논리 이름. role 과 role_name 중 하나만 지정"
  type = map(object({
    name      = string
    role      = optional(string) # 이 모듈 roles 의 key (같이 만든 역할)
    role_name = optional(string) # 외부 역할 이름 (이 모듈 밖에서 만든 역할)
    tags      = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for p in var.instance_profiles : (p.role == null) != (p.role_name == null)])
    error_message = "instance_profiles 의 role 과 role_name 중 하나만 지정한다."
  }
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
