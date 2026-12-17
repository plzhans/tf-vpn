variable "subnets" {
  description = "서브넷 설정 (subnet_*.hcl). key = 논리 이름"
  type = map(object({
    name                    = string
    vpc_id                  = string
    cidr                    = string
    az                      = string
    map_public_ip_on_launch = optional(bool)
    tags                    = optional(map(string))
  }))
}
