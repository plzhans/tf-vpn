variable "name" {
  description = "인스턴스 이름 (Name 태그)"
  type        = string
}

variable "ami_id" {
  description = "AMI ID. null 이면 ami_ssm_parameter 로 조회"
  type        = string
  default     = null
}

variable "ami_ssm_parameter" {
  description = "AMI ID 를 담은 SSM 파라미터 이름 (예: /aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id)"
  type        = string
  default     = null
}

variable "instance_type" {
  description = "인스턴스 타입"
  type        = string
}

variable "subnet_id" {
  description = "서브넷 ID"
  type        = string
}

variable "security_group_ids" {
  description = "보안 그룹 ID 목록"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "key_name" {
  description = "SSH 키페어 이름"
  type        = string
  default     = null
}

variable "iam_instance_profile" {
  description = "IAM instance profile 이름"
  type        = string
  default     = null
}

variable "source_dest_check" {
  description = "Source/Destination 체크 (라우터/NAT 역할이면 false)"
  type        = bool
  default     = true
  nullable    = false
}

variable "user_data" {
  description = "userdata 스크립트"
  type        = string
  default     = null
}

variable "user_data_replace_on_change" {
  description = "userdata 변경 시 인스턴스 재생성"
  type        = bool
  default     = true
  nullable    = false
}

variable "root_volume_type" {
  description = "루트 볼륨 타입"
  type        = string
  default     = "gp3"
  nullable    = false
}

variable "root_volume_size" {
  description = "루트 볼륨 크기 (GiB)"
  type        = number
  default     = 8
  nullable    = false
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
