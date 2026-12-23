variable "name" {
  description = "VPC Name 태그. 기존 VPC 를 쓰면 쓰지 않는다"
  type        = string
}

variable "cidr" {
  description = "이 네트워크의 대역. 새 VPC 면 기본 대역, vpc_id 를 주면 그 VPC 에 보조 대역으로 붙인다"
  type        = string
}

variable "vpc_id" {
  description = "다른 곳이 만든 VPC 를 쓸 때. 주면 VPC / IGW / 기본 SG 를 만들지 않는다 (igw_id 도 준다)"
  type        = string
  default     = null
}

variable "igw_id" {
  description = "기존 VPC 의 IGW (vpc_id 와 같이)"
  type        = string
  default     = null

  validation {
    condition     = (var.vpc_id == null) == (var.igw_id == null)
    error_message = "vpc_id 와 igw_id 는 같이 준다."
  }
}

variable "igw_name" {
  description = "새 VPC 의 IGW Name 태그. 비우면 <name>-IGW"
  type        = string
  default     = null
}

variable "enable_dns_support" {
  type    = bool
  default = true
}

variable "enable_dns_hostnames" {
  type    = bool
  default = true
}

variable "manage_default_security_group" {
  description = "새 VPC 의 기본 SG 규칙을 비운다 (실수로 쓰지 않게)"
  type        = bool
  default     = true
}

variable "default_security_group_name" {
  description = "비우면 <name>-default-sg-unused"
  type        = string
  default     = null
}

variable "public_subnets" {
  description = "퍼블릭 서브넷 (0.0.0.0/0 → IGW). key = 고정 이름 (예: AZ 접미사)"
  type = map(object({
    name                    = string
    cidr                    = string
    az                      = string
    map_public_ip_on_launch = optional(bool, false)
  }))
  default  = {}
  nullable = false
}

variable "public_route_table_name" {
  description = "퍼블릭 라우트 테이블 Name 태그. 비우면 <name>-RTB-PUBLIC"
  type        = string
  default     = null
}

variable "tags" {
  description = "모든 리소스에 붙일 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
