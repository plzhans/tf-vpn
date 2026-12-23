variable "vpc" {
  description = "노드 네트워크 (network_vpc_egress.hcl). 기본 리전은 vpc_id / igw_id 가 있다 (vpc 유닛 VPC 에 대역만 붙인다). 안 켠 리전은 빈 map"
  type = map(object({
    name                        = string
    cidr                        = string
    vpc_id                      = optional(string)
    igw_id                      = optional(string)
    igw_name                    = string
    public_route_table_name     = string
    default_security_group_name = string
    public_subnet = object({
      name                    = string
      map_public_ip_on_launch = bool
    })
  }))
  default = {}
}

variable "vpc_security_group" {
  description = "노드 보안 그룹 (network_vpc_egress.hcl). key = 노드"
  type = map(object({
    name          = string
    description   = string
    ingress_rules = any
    egress_rules  = any
  }))
  default = {}
}

variable "instance_type" {
  description = "노드 인스턴스 타입. 이 타입을 파는 AZ 에만 서브넷을 만든다. 안 켠 리전은 null"
  type        = string
  default     = null
}

variable "region_numbers" {
  description = "VPN 리전 → 대역 번호 (com.hcl aws_regions). 한 번 정하면 고정 (바꾸면 VPN 전용 VPC 와 클라이언트 터널 주소가 바뀐다)"
  type        = map(number)

  validation {
    condition     = length(distinct(values(var.region_numbers))) == length(var.region_numbers)
    error_message = "com.hcl aws_regions 의 number 가 겹친다 (리전 블록이 겹친다)."
  }
}

variable "region" {
  description = "이 리전 유닛의 리전 (폴더 이름). AZ 이름에서 리전을 떼어 AZ 글자를 얻는다"
  type        = string
}
