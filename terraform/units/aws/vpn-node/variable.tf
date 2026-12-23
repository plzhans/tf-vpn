variable "cloudwatch" {
  description = "노드 로그 그룹 (node_cloudwatch_egress.hcl). 켰을 때만. key = 노드"
  type        = map(object({ name = string, retention_in_days = number }))
  default     = {}
}

variable "ec2_asg" {
  description = "노드 Auto Scaling Group, 1대 (node_ec2_egress.hcl + vpn-network 서브넷 / SG). key = 노드"
  type = map(object({
    name               = string
    number             = number
    root_volume_name   = string
    ami_ssm_parameter  = string
    instance_type      = string
    subnet_ids         = list(string)
    security_group_ids = list(string)
    iam                = object({ managed_policy_arns = list(string), inline_policies = map(string) })
    user_data          = string
    wireguard = object({
      port                        = number
      tunnel_cidr                 = string
      client_address              = string
      client_dns                  = string
      server_public_key_parameter = string
      client_allowed_ips          = string
    })
  }))

  validation {
    condition     = alltrue([for i in values(var.ec2_asg) : i.number >= 1 && i.number <= 999 && floor(i.number) == i.number])
    error_message = "노드 번호는 1 ~ 999 의 정수여야 한다 (node_config.hcl node_number). 이름과 DNS 에 3자리로 들어간다."
  }
  default = {}
}

variable "eip" {
  description = "노드 EIP (node_eip_egress.hcl). key = 노드"
  type        = map(object({ name = string }))
  default     = {}
}
