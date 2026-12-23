# 서비스 연결 역할은 계정에 하나라 콘솔 / 다른 도구가 먼저 만들었을 수 있다.
# 있으면 가져오고 없으면 만든다 (import 블록은 루트에만 둘 수 있어 유닛에 둔다)
data "aws_iam_roles" "service_linked" {
  for_each = var.service_linked_roles

  name_regex  = "^${each.value.role_name}$"
  path_prefix = "/aws-service-role/${each.value.aws_service_name}/"
}

import {
  for_each = { for k, d in data.aws_iam_roles.service_linked : k => one(d.arns) if length(d.arns) > 0 }

  to = module.iam_service_linked_role.aws_iam_service_linked_role.this[each.key]
  id = each.value
}

module "iam_service_linked_role" {
  source = "../../../../../modules/aws/iam-service-linked-role"

  roles = var.service_linked_roles
}
