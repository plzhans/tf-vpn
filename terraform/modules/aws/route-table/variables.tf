variable "name" {
  description = "라우트 테이블 이름 (Name 태그)"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "routes" {
  description = "라우트 목록. 대상(gateway_id 등)은 하나만 지정"
  type = list(object({
    destination_cidr_block = string
    gateway_id             = optional(string)
    nat_gateway_id         = optional(string)
    transit_gateway_id     = optional(string)
    network_interface_id   = optional(string)
  }))
  default  = []
  nullable = false
}

variable "subnet_ids" {
  description = "연결할 서브넷. key = 논리 이름, value = 서브넷 ID"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
