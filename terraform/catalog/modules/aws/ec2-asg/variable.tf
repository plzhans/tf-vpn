variable "enabled" {
  description = "false 면 아무것도 만들지 않는다 (있던 것은 apply 때 삭제)"
  type        = bool
  default     = true
  nullable    = false
}

variable "role_name" {
  type = string
}

variable "role_description" {
  type    = string
  default = null
}

variable "managed_policy_arns" {
  description = "역할에 붙일 관리형 정책"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "inline_policies" {
  description = "역할 인라인 정책. key = 정책 이름, 값 = 정책 JSON"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "instance_profile_name" {
  type = string
}

variable "launch_template_name" {
  type = string
}

variable "asg_name" {
  type = string
}

variable "log_group_name" {
  description = "주면 CloudWatch 로그 그룹을 만든다 (인스턴스 agent 용)"
  type        = string
  default     = null
}

variable "log_group_retention_days" {
  description = "로그 보관 일수 (CloudWatch 최소 1)"
  type        = number
  default     = 1
  nullable    = false
}

variable "log_group_kms_key_arn" {
  description = "로그 그룹을 암호화할 KMS 키. 비우면 AWS 관리 키"
  type        = string
  default     = null
}

variable "image_id" {
  description = "AMI id, 또는 resolve:ssm:<파라미터> (띄울 때 읽는다)"
  type        = string
}

variable "instance_type" {
  type = string
}

variable "security_group_ids" {
  type     = list(string)
  default  = []
  nullable = false
}

variable "associate_public_ip_address" {
  description = "인스턴스 공인 IP 할당. 비우면 서브넷 기본값 (map_public_ip_on_launch) 을 따른다"
  type        = bool
  default     = null
}

variable "user_data" {
  description = "렌더링된 userdata (평문, 모듈이 base64 로 넣는다)"
  type        = string
  default     = null

  validation {
    condition     = var.user_data == null || length(coalesce(var.user_data, "")) <= 16384
    error_message = "userdata 는 16KB 까지."
  }
}

variable "update_default_version" {
  description = "시작 템플릿을 바꿀 때 기본 버전도 올린다"
  type        = bool
  default     = true
  nullable    = false
}

variable "metadata_http_endpoint" {
  type     = string
  default  = "enabled"
  nullable = false
}

variable "metadata_http_tokens" {
  description = "required = IMDSv2 만"
  type        = string
  default     = "required"
  nullable    = false
}

variable "metadata_instance_tags" {
  description = "enabled 면 인스턴스 태그를 IMDS 로 읽을 수 있다"
  type        = string
  default     = "enabled"
  nullable    = false
}

variable "root_device_name" {
  description = "AMI 의 루트 디바이스 이름과 같아야 한다"
  type        = string
  default     = "/dev/sda1"
  nullable    = false
}

variable "root_volume_type" {
  type     = string
  default  = "gp3"
  nullable = false
}

variable "root_volume_size" {
  type     = number
  default  = 8
  nullable = false
}

variable "root_volume_encrypted" {
  type     = bool
  default  = true
  nullable = false
}

variable "root_volume_delete_on_termination" {
  type     = bool
  default  = true
  nullable = false
}

variable "instance_tags" {
  description = "띄운 인스턴스 태그 (default_tags, tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "volume_tags" {
  description = "띄운 볼륨 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "network_interface_tags" {
  description = "띄운 ENI 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "subnet_ids" {
  description = "여러 AZ 를 주면 자리 있는 AZ 에 띄운다"
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = !var.enabled || length(var.subnet_ids) > 0
    error_message = "subnet_ids 는 하나 이상."
  }
}

variable "asg_min_size" {
  description = "최소 대수. 이 밑으로 줄이지 않는다"
  type        = number
  default     = 0
  nullable    = false
}

variable "asg_max_size" {
  description = "최대 대수. 이 위로 늘리지 않는다"
  type        = number
  default     = 0
  nullable    = false
}

variable "asg_desired_capacity" {
  description = "평소 유지할 대수"
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.asg_min_size <= var.asg_desired_capacity && var.asg_desired_capacity <= var.asg_max_size
    error_message = "asg_min_size <= asg_desired_capacity <= asg_max_size."
  }
}

variable "health_check_type" {
  type     = string
  default  = "EC2"
  nullable = false
}

variable "wait_for_capacity_timeout" {
  description = "apply 가 desired 대수가 뜰 때까지 기다리는 시간 (0 이면 안 기다림)"
  type        = string
  default     = "5m"
  nullable    = false
}

variable "refresh_strategy" {
  description = "시작 템플릿이 바뀌면 instance refresh"
  type        = string
  default     = "Rolling"
  nullable    = false
}

variable "refresh_min_healthy_percentage" {
  description = "instance refresh 중 최소로 살아 있을 비율. 0 이면 이전 인스턴스를 먼저 끈다"
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.refresh_min_healthy_percentage >= 0 && var.refresh_min_healthy_percentage <= 100
    error_message = "0 ~ 100."
  }
}

variable "refresh_max_healthy_percentage" {
  description = "instance refresh 중 최대로 떠 있을 비율. 200 이면 새 인스턴스를 먼저 띄운다"
  type        = number
  default     = 100
  nullable    = false

  validation {
    condition     = var.refresh_max_healthy_percentage >= 100 && var.refresh_max_healthy_percentage <= 200
    error_message = "100 ~ 200."
  }

  validation {
    condition     = var.refresh_max_healthy_percentage - var.refresh_min_healthy_percentage <= 100 && !(var.refresh_min_healthy_percentage == 100 && var.refresh_max_healthy_percentage == 100)
    error_message = "max - min 은 100 이하, 둘 다 100 이면 교체할 수 없다."
  }
}

variable "refresh_instance_warmup" {
  description = "새 인스턴스가 준비될 때까지 기다리는 초"
  type        = number
  default     = 300
  nullable    = false
}

variable "tags" {
  description = "모든 리소스에 붙일 태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
