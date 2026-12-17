variable "eips" {
  description = "EIP. key = 논리 이름"
  type = map(object({
    name        = string           # Name 태그
    instance_id = optional(string) # 붙일 인스턴스 (null 이면 붙이지 않는다)
    tags        = optional(map(string), {})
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
