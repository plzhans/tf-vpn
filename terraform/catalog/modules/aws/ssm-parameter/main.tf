locals {
  # 이미 있는 파라미터를 찾을 경로 (리전 + 부모 경로마다 한 번)
  lookup_paths = var.import_existing ? {
    for k, p in var.parameters : "${coalesce(p.region, "-")}|${dirname(p.name)}" => {
      region = p.region
      path   = dirname(p.name)
    }...
  } : {}
}

# 다른 state 가 만들었거나 (unit 경로가 바뀌어 state 가 새로 시작) destroy 에서 빠져 남은 파라미터는 가져온다
data "aws_ssm_parameters_by_path" "existing" {
  for_each = { for k, v in local.lookup_paths : k => v[0] }

  region          = each.value.region
  path            = each.value.path
  recursive       = false
  with_decryption = false
}

import {
  for_each = { for k, p in var.parameters : k => p if !p.retain && contains(try(data.aws_ssm_parameters_by_path.existing["${coalesce(p.region, "-")}|${dirname(p.name)}"].names, []), p.name) }

  to = aws_ssm_parameter.this[each.key]
  id = each.value.name
}

import {
  for_each = { for k, p in var.parameters : k => p if p.retain && contains(try(data.aws_ssm_parameters_by_path.existing["${coalesce(p.region, "-")}|${dirname(p.name)}"].names, []), p.name) }

  to = aws_ssm_parameter.retained[each.key]
  id = each.value.name
}

# retain 을 바꾸면 주소가 바뀌어 다시 만든다
# (true → false 는 prevent_destroy 에 막힌다)
resource "aws_ssm_parameter" "this" {
  for_each = { for k, p in var.parameters : k => p if !p.retain }

  region      = each.value.region
  name        = each.value.name
  description = each.value.description
  type        = each.value.type
  value       = each.value.value

  tags = merge(var.tags, each.value.tags)
}

ephemeral "random_password" "generated" {
  for_each = { for k, p in var.parameters : k => p if p.generate }

  length = each.value.generate_length
}

resource "aws_ssm_parameter" "retained" {
  for_each = { for k, p in var.parameters : k => p if p.retain }

  region      = each.value.region
  name        = each.value.name
  description = each.value.description
  type        = each.value.type

  value = each.value.write_only ? null : each.value.value
  value_wo = !each.value.write_only ? null : !each.value.generate ? each.value.value : (
    each.value.generate_encoding == "base64sha256"
    ? base64sha256(ephemeral.random_password.generated[each.key].result)
    : ephemeral.random_password.generated[each.key].result
  )
  value_wo_version = each.value.write_only ? 1 : null

  tags = merge(var.tags, each.value.tags)

  lifecycle {
    prevent_destroy = true
    # 가져온 파라미터는 state 에 value_wo_version 이 없어 새 값 (새 서버 키) 으로 덮어쓰게 된다
    ignore_changes = [value, value_wo_version]
  }
}
