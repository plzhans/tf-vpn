variable "groups" {
  description = "Auto Scaling Group (인스턴스 1대). key = 논리 이름"
  type = map(object({
    # IAM 이름과 인스턴스 Name 태그에도 쓴다: 리전이 달라도 계정에서 유일해야 함
    name               = string
    ami_id             = optional(string)
    ami_ssm_parameter  = optional(string)
    instance_type      = string
    subnet_ids         = list(string)
    security_group_ids = optional(list(string), [])
    user_data          = optional(string)

    wait_for_capacity_timeout = optional(string, "5m")

    root_device_name = optional(string, "/dev/sda1")
    root_volume_name = optional(string)
    root_volume_type = optional(string, "gp3")
    root_volume_size = optional(number, 8)

    iam = optional(object({
      # 주면 역할을 만들지 않고 아래 정책도 무시
      role_arn            = optional(string)
      managed_policy_arns = optional(list(string), [])
      inline_policies     = optional(map(string), {})
    }), {})

    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for g in var.groups : g.ami_id != null || g.ami_ssm_parameter != null])
    error_message = "ami_id 또는 ami_ssm_parameter 중 하나는 지정해야 한다."
  }

  validation {
    condition     = alltrue([for g in var.groups : length(g.subnet_ids) > 0])
    error_message = "subnet_ids 는 하나 이상. 여러 AZ 를 주면 자리 있는 AZ 에 띄운다."
  }

  validation {
    condition = alltrue([for g in var.groups :
      g.iam.role_arn == null || (length(g.iam.managed_policy_arns) == 0 && length(g.iam.inline_policies) == 0)
    ])
    error_message = "외부 역할(iam.role_arn) 에는 정책을 붙이지 않는다. 정책은 그 역할을 관리하는 쪽에서 붙인다."
  }
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
