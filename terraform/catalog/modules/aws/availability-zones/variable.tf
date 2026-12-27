variable "enabled" {
  description = "false 면 리전 API 를 부르지 않고 빈 목록"
  type        = bool
  default     = true
  nullable    = false
}

variable "instance_type" {
  description = "주면 이 타입을 파는 AZ 만"
  type        = string
  default     = null
}

variable "zone_types" {
  description = "availability-zone / local-zone / wavelength-zone"
  type        = list(string)
  default     = ["availability-zone"]
  nullable    = false
}

variable "state" {
  type     = string
  default  = "available"
  nullable = false
}
