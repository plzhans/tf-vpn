locals {
  # 관리형 정책 연결 (key = 역할key/정책ARN)
  attachments = { for a in flatten([
    for k, r in var.roles : [for arn in r.managed_policy_arns : { key = "${k}/${arn}", role = k, policy_arn = arn }]
  ]) : a.key => a }

  # 인라인 정책 (key = 역할key/정책이름)
  inline_policies = { for p in flatten([
    for k, r in var.roles : [for name, policy in r.inline_policies : { key = "${k}/${name}", role = k, name = name, policy = policy }]
  ]) : p.key => p }
}

resource "aws_iam_role" "this" {
  for_each = var.roles

  name        = each.value.name
  description = each.value.description

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = each.value.assume_role_services }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = merge(var.tags, each.value.tags)
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = local.attachments

  role       = aws_iam_role.this[each.value.role].name
  policy_arn = each.value.policy_arn
}

resource "aws_iam_role_policy" "this" {
  for_each = local.inline_policies

  name   = each.value.name
  role   = aws_iam_role.this[each.value.role].id
  policy = each.value.policy
}

# Instance profile (EC2 에 역할을 붙일 때). role = 이 모듈의 역할 key, role_name = 외부 역할
resource "aws_iam_instance_profile" "this" {
  for_each = var.instance_profiles

  name = each.value.name
  role = each.value.role != null ? aws_iam_role.this[each.value.role].name : each.value.role_name

  tags = merge(var.tags, each.value.tags)
}
