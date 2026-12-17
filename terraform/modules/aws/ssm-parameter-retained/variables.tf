variable "parameters" {
  description = "SSM 파라미터. key = 논리 이름"
  type = map(object({
    name          = string # 예: /hvpn/prod/wireguard/server/private-key
    description   = optional(string)
    type          = optional(string, "String") # String | StringList | SecureString
    initial_value = string                     # 처음 만들 때 넣을 값 (이후 수정은 추적하지 않는다)
    write_only    = optional(bool, false)      # true 면 값을 state 에 남기지 않는다
    tags          = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for p in var.parameters : contains(["String", "StringList", "SecureString"], p.type)])
    error_message = "type 은 String, StringList, SecureString 중 하나여야 한다."
  }
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
