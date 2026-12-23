variable "service_linked_roles" {
  description = "서비스 연결 역할. iam_*.hcl 의 locals.service_linked_role 을 합친 것"
  type = map(object({
    aws_service_name = string
    role_name        = string
  }))
}
