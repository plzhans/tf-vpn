variable "ec2s" {
  description = "EC2 설정 (ec2_*.hcl). key = 논리 이름"
  type = map(object({
    name                 = string
    ami_id               = optional(string)
    ami_ssm_parameter    = optional(string)
    instance_type        = string
    subnet_id            = string
    security_group_ids   = optional(list(string))
    key_name             = optional(string)
    iam_instance_profile = optional(string)
    root_volume_size     = optional(number)
    user_data            = optional(string)
    tags                 = optional(map(string))
  }))
}

variable "eip_associations" {
  description = "EIP 연결. key = 논리 이름"
  type = map(object({
    ec2_key       = string
    allocation_id = string
  }))
}
