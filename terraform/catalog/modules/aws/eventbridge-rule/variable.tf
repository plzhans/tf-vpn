variable "enabled" {
  description = "false 면 아무것도 만들지 않는다 (있던 것은 apply 때 삭제)"
  type        = bool
  default     = true
  nullable    = false
}

variable "name" {
  type = string
}

variable "description" {
  type    = string
  default = null
}

variable "event_bus_name" {
  type     = string
  default  = "default"
  nullable = false
}

variable "event_pattern" {
  description = "이벤트 패턴 (객체, 모듈이 JSON 으로)"
  type        = any
}

variable "targets" {
  description = "key = target_id. lambda_permission = true 면 이 규칙이 그 함수를 부를 권한도 만든다"
  type = map(object({
    arn      = string
    role_arn = optional(string)
    input    = optional(string)

    retry_policy = optional(object({
      maximum_event_age_in_seconds = optional(number, 3600)
      maximum_retry_attempts       = optional(number, 3)
    }))
    dead_letter_arn = optional(string)

    lambda_permission       = optional(bool, false)
    permission_statement_id = optional(string)
  }))
  default  = {}
  nullable = false
}

variable "tags" {
  type     = map(string)
  default  = {}
  nullable = false
}
