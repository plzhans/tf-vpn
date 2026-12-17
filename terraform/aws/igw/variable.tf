variable "igws" {
  description = "Internet Gateway 설정 (igw_*.hcl). key = 논리 이름"
  type = map(object({
    name   = string
    vpc_id = string
    tags   = optional(map(string))
  }))
}
