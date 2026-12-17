variable "instances" {
  description = "EC2 인스턴스. key = 논리 이름"
  type = map(object({
    name               = string           # Name 태그. 역할 / instance profile 이름의 접두사
    ami_id             = optional(string) # null 이면 ami_ssm_parameter 로 조회
    ami_ssm_parameter  = optional(string) # AMI ID 를 담은 SSM 파라미터 (예: /aws/service/canonical/ubuntu/...)
    instance_type      = string
    subnet_id          = string
    security_group_ids = optional(list(string), [])
    key_name           = optional(string)     # SSH 키페어 (없으면 SSM Session Manager 로 접속)
    source_dest_check  = optional(bool, true) # 라우터 / NAT 역할이면 false

    stop_protection        = optional(bool, false) # 중지 보호 (disable_api_stop)
    termination_protection = optional(bool, false) # 종료 보호 (disable_api_termination). 켜면 destroy / 교체가 막힌다

    user_data                   = optional(string)
    user_data_replace_on_change = optional(bool, true) # userdata 변경 시 인스턴스 재생성

    root_volume_type = optional(string, "gp3")
    root_volume_size = optional(number, 8) # GiB

    # IAM 역할. 기본은 <name>-role 을 만든다
    iam = optional(object({
      role_arn            = optional(string)           # 외부 역할 ARN (주면 역할을 만들지 않는다)
      managed_policy_arns = optional(list(string), []) # 만든 역할에 붙일 관리형 정책
      inline_policies     = optional(map(string), {})  # 만든 역할에 넣을 인라인 정책 (이름 → JSON)
    }), {})

    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for i in var.instances : i.ami_id != null || i.ami_ssm_parameter != null])
    error_message = "ami_id 또는 ami_ssm_parameter 중 하나는 지정해야 한다."
  }

  validation {
    condition = alltrue([for i in var.instances :
      i.iam.role_arn == null || (length(i.iam.managed_policy_arns) == 0 && length(i.iam.inline_policies) == 0)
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
