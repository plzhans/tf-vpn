# retain 을 바꾸면 주소가 바뀌어 다시 만든다
# (true → false 는 prevent_destroy 에 막힌다)
resource "aws_ssm_parameter" "this" {
  for_each = { for k, p in var.parameters : k => p if !p.retain }

  name        = each.value.name
  description = each.value.description
  type        = each.value.type
  value       = each.value.value

  tags = merge(var.tags, each.value.tags)
}

ephemeral "random_password" "generated" {
  for_each = { for k, p in var.parameters : k => p if p.generate }

  length = 64
}

resource "aws_ssm_parameter" "retained" {
  for_each = { for k, p in var.parameters : k => p if p.retain }

  name        = each.value.name
  description = each.value.description
  type        = each.value.type

  value = each.value.write_only ? null : each.value.value
  # WireGuard 키 형식 = 32바이트 base64
  value_wo = each.value.write_only ? try(
    base64sha256(ephemeral.random_password.generated[each.key].result),
    each.value.value,
  ) : null
  value_wo_version = each.value.write_only ? 1 : null

  tags = merge(var.tags, each.value.tags)

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [value]
  }
}
