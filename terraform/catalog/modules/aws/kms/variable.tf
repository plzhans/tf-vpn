variable "keys" {
  description = "대칭 암호화 키 (키마다 월 과금). key = 고정 이름, name = alias / Name 태그. policy 를 비우면 AWS 기본 키 정책"
  type = map(object({
    name                    = string
    description             = optional(string)
    policy                  = optional(string)
    enable_key_rotation     = optional(bool, true)
    deletion_window_in_days = optional(number, 30)
  }))
  default  = {}
  nullable = false
}

variable "tags" {
  description = "모든 리소스에 붙일 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
