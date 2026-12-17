variable "parameters" {
  description = "SSM 파라미터 설정 (vpn_server_key.hcl). key = 논리 이름"
  type = map(object({
    name          = string
    description   = optional(string)
    type          = optional(string, "String")
    initial_value = string
    write_only    = optional(bool, false)
    tags          = optional(map(string), {})
  }))
}
