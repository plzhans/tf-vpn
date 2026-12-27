variable "parameters" {
  description = "SSM 파라미터. key = 논리 이름. region 을 비우면 provider 리전"
  type = map(object({
    name        = string
    region      = optional(string)
    description = optional(string)
    type        = optional(string, "String")
    value       = optional(string)
    retain      = optional(bool, false)
    write_only  = optional(bool, false)
    generate    = optional(bool, false)
    # generate 일 때: 임의 문자열 길이, 넣기 전 변환 (raw = 그대로, base64sha256 = sha256 의 base64)
    generate_length   = optional(number, 64)
    generate_encoding = optional(string, "raw")
    tags              = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for p in var.parameters : contains(["String", "StringList", "SecureString"], p.type)])
    error_message = "type 은 String, StringList, SecureString 중 하나여야 한다."
  }

  validation {
    condition     = alltrue([for p in var.parameters : contains(["raw", "base64sha256"], p.generate_encoding)])
    error_message = "generate_encoding 은 raw 또는 base64sha256."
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

variable "import_existing" {
  description = "같은 이름의 파라미터가 이미 있으면 state 로 가져온다 (없으면 만든다)"
  type        = bool
  default     = true
  nullable    = false
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
