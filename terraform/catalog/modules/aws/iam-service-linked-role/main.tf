# 서비스 연결 역할은 계정에 하나라 콘솔 / 다른 도구가 먼저 만들었을 수 있다.
# 있으면 가져오고 없으면 만든다 (custom_suffix 없는 기본 역할만)
data "aws_iam_roles" "existing" {
  for_each = { for k, r in var.roles : k => r if r.custom_suffix == null }

  path_prefix = "/aws-service-role/${each.value.aws_service_name}/"
}

import {
  for_each = { for k, d in data.aws_iam_roles.existing : k => one(d.arns) if length(d.arns) == 1 }

  to = aws_iam_service_linked_role.this[each.key]
  id = each.value
}

resource "aws_iam_service_linked_role" "this" {
  for_each = var.roles

  aws_service_name = each.value.aws_service_name
  custom_suffix    = each.value.custom_suffix
  description      = each.value.description

  tags = each.value.tags
}
