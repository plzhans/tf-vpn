variable "networks" {
  description = "네트워크. key = 논리 이름. create = true 또는 기존 vpc_id / subnet_id 중 하나"
  type = map(object({
    name        = string                # 새로 만들 VPC 이름 (네트워크 리소스 이름의 접두사)
    create      = optional(bool, false) # true 면 vpc, subnet, igw, rtb 를 새로 만든다. 실수로 만들지 않도록 명시해야만 만든다
    vpc_id      = optional(string)      # 기존 VPC. subnet_id 없이 주면 여기에 서브넷 + 라우트 테이블을 만든다 (IGW 가 붙어 있어야 함)
    subnet_id   = optional(string)      # 기존 퍼블릭 서브넷 (0.0.0.0/0 → IGW). vpc_id 와 같이 주면 서브넷의 VPC 와 같아야 함
    vpc_cidr    = optional(string)      # 새로 만들 VPC 대역 (create)
    subnet_cidr = optional(string)      # 새로 만들 서브넷 대역 (create 또는 vpc_id. VPC 대역 안의 빈 대역)
    az          = optional(string)      # 새로 만들 서브넷의 가용영역 (예: ap-south-1a)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for n in var.networks : n.create != (n.vpc_id != null || n.subnet_id != null)])
    error_message = "네트워크는 create = true 또는 기존 vpc_id / subnet_id 중 하나로 지정해야 한다 (둘 다 없거나, create 와 기존 ID 를 같이 줄 수 없다)."
  }

  validation {
    condition     = alltrue([for n in var.networks : n.vpc_id == null || can(regex("^vpc-[0-9a-f]+$", n.vpc_id))])
    error_message = "vpc_id 는 vpc-xxxx 형식이어야 한다 (빈 값 불가)."
  }

  validation {
    condition     = alltrue([for n in var.networks : n.subnet_id == null || can(regex("^subnet-[0-9a-f]+$", n.subnet_id))])
    error_message = "subnet_id 는 subnet-xxxx 형식이어야 한다 (빈 값 불가)."
  }

  validation {
    condition     = alltrue([for n in var.networks : !n.create || n.vpc_cidr != null])
    error_message = "create = true 면 vpc_cidr 가 필요하다."
  }

  validation {
    condition     = alltrue([for n in var.networks : n.subnet_id != null || (n.subnet_cidr != null && n.az != null)])
    error_message = "서브넷을 새로 만들면 (subnet_id 없음) subnet_cidr 와 az 가 필요하다."
  }
}

variable "tags" {
  description = "추가 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
