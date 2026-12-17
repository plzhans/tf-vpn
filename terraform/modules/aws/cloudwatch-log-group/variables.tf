variable "log_groups" {
  description = "로그 그룹. key = 논리 이름"
  type = map(object({
    name              = string              # 예: /hvpn/prod/vpn-node
    retention_in_days = optional(number, 7) # 보관 기간 (일)
    tags              = optional(map(string), {})
  }))
  default  = {}
  nullable = false
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
