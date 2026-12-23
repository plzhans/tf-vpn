variable "eips" {
  description = "EIP. key = 논리 이름"
  type = map(object({
    name                 = string
    instance_id          = optional(string)
    network_interface_id = optional(string)
    tags                 = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for e in var.eips : e.instance_id == null || e.network_interface_id == null])
    error_message = "instance_id 와 network_interface_id 중 하나만 준다."
  }
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
