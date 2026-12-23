variable "parameters" {
  description = "SSM 파라미터. key = 논리 이름"
  type = map(object({
    name        = string
    description = optional(string)
    type        = optional(string, "String")
    value       = optional(string)
    retain      = optional(bool, false)
    write_only  = optional(bool, false)
    generate    = optional(bool, false)
    tags        = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for p in var.parameters : contains(["String", "StringList", "SecureString"], p.type)])
    error_message = "type 은 String, StringList, SecureString 중 하나여야 한다."
  }

  validation {
    condition     = alltrue([for p in var.parameters : (p.value != null) != p.generate])
    error_message = "value 와 generate = true 중 하나만 준다."
  }

  validation {
    condition     = alltrue([for p in var.parameters : !p.generate || p.write_only])
    error_message = "generate = true 는 write_only = true 와 같이 써야 한다 (만든 값이 state 에 남지 않게)."
  }

  validation {
    condition     = alltrue([for p in var.parameters : !p.write_only || p.retain])
    error_message = "write_only = true 는 retain = true 와 같이 써야 한다."
  }
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
