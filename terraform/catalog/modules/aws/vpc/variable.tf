variable "enabled" {
  description = "false 면 아무것도 만들지 않는다 (있던 것은 apply 때 삭제)"
  type        = bool
  default     = true
  nullable    = false
}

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
  description = "새 VPC 의 IGW Name 태그. 비우면 name"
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
  description = "새 VPC 기본 SG 의 Name 태그. 비우면 name"
  type        = string
  default     = null
}

variable "public_subnets" {
  description = "퍼블릭 서브넷 (public_route_cidr → IGW). key = 고정 이름 (예: AZ 접미사), name 을 비우면 <name>-public-<key>"
  type = map(object({
    cidr                    = string
    az                      = string
    name                    = optional(string)
    map_public_ip_on_launch = optional(bool, false)
  }))
  default  = {}
  nullable = false
}

variable "public_route_cidr" {
  description = "퍼블릭 라우트 테이블의 IGW 행 대상"
  type        = string
  default     = "0.0.0.0/0"
  nullable    = false
}

variable "public_route_table_name" {
  description = "퍼블릭 라우트 테이블 Name 태그. 비우면 name"
  type        = string
  default     = null
}

variable "flow_log" {
  description = "VPC Flow Logs → CloudWatch Logs (과금). vpc_id 를 주면 그 VPC 전체를 기록한다. 이름을 비우면 name 에서 만든다 (role_name 은 계정 전체에서 겹치지 않게)"
  type = object({
    enabled        = optional(bool, false)
    name           = optional(string)
    log_group_name = optional(string)
    retention_days = optional(number, 1)
    # 비우면 AWS 관리 키
    kms_key_arn = optional(string)
    role_name   = optional(string)
    policy_name = optional(string, "FLOW-LOG")
    # ALL / ACCEPT / REJECT
    traffic_type = optional(string, "ALL")
    # 60 또는 600 (초). 짧을수록 로그가 많다
    max_aggregation_interval = optional(number, 600)
  })
  default  = {}
  nullable = false
}

variable "tags" {
  description = "모든 리소스에 붙일 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
