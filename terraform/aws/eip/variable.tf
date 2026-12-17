variable "eips" {
  description = "EIP 설정 (eip_*.hcl). key = 논리 이름"
  type = map(object({
    name = string
    tags = optional(map(string))
  }))
}
