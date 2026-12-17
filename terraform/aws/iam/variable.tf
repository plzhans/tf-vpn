variable "roles" {
  description = "IAM 역할 설정 (iam_*.hcl 의 role). key = 논리 이름"
  type = map(object({
    name                 = string
    description          = optional(string)
    assume_role_services = list(string)
    managed_policy_arns  = optional(list(string))
    tags                 = optional(map(string))
  }))
}

variable "instance_profiles" {
  description = "Instance profile 설정 (iam_*.hcl 의 instance_profile). key = 논리 이름"
  type = map(object({
    name     = string
    role_key = string
    tags     = optional(map(string))
  }))
}
