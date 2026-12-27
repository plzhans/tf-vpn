variable "roles" {
  description = "key → 서비스 연결 역할"
  type = map(object({
    aws_service_name = string
    custom_suffix    = optional(string)
    description      = optional(string)
    tags             = optional(map(string), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for r in values(var.roles) : endswith(r.aws_service_name, ".amazonaws.com")])
    error_message = "aws_service_name 은 <서비스>.amazonaws.com"
  }
}
