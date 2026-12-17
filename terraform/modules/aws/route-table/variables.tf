variable "route_tables" {
  description = "라우트 테이블. key = 논리 이름"
  type = map(object({
    name   = string # Name 태그
    vpc_id = string

    # 라우트 목록. 대상(gateway_id 등)은 하나만 지정
    routes = optional(list(object({
      destination_cidr_block = string
      gateway_id             = optional(string)
      nat_gateway_id         = optional(string)
      transit_gateway_id     = optional(string)
      network_interface_id   = optional(string)
    })), [])

    subnet_ids = optional(map(string), {}) # 연결할 서브넷. key = 논리 이름, value = 서브넷 ID
    tags       = optional(map(string), {})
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
