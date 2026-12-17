variable "subnets" {
  description = "서브넷. key = 논리 이름"
  type = map(object({
    name                    = string # Name 태그
    vpc_id                  = string
    cidr                    = string
    az                      = string                # 가용 영역 (예: ap-northeast-2a)
    map_public_ip_on_launch = optional(bool, false) # 인스턴스 생성 시 퍼블릭 IP 자동 할당
    tags                    = optional(map(string), {})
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
