variable "route_tables" {
  description = "라우트 테이블 설정 (rtb_*.hcl). key = 논리 이름"
  type = map(object({
    name   = string
    vpc_id = string
    routes = optional(list(object({
      destination_cidr_block = string
      gateway_id             = optional(string)
      nat_gateway_id         = optional(string)
      transit_gateway_id     = optional(string)
      network_interface_id   = optional(string)
    })))
    subnet_ids = optional(map(string))
    tags       = optional(map(string))
  }))
}
