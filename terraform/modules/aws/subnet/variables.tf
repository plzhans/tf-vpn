variable "name" {
  description = "서브넷 이름 (Name 태그)"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "cidr" {
  description = "서브넷 CIDR"
  type        = string
}

variable "az" {
  description = "가용 영역 (예: ap-northeast-2a)"
  type        = string
}

variable "map_public_ip_on_launch" {
  description = "인스턴스 생성 시 퍼블릭 IP 자동 할당"
  type        = bool
  default     = false
  nullable    = false
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
