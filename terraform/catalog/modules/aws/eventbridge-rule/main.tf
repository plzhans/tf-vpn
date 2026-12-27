locals {
  count   = var.enabled ? 1 : 0
  targets = var.enabled ? var.targets : {}
}

resource "aws_cloudwatch_event_rule" "this" {
  count = local.count

  name           = var.name
  description    = var.description
  event_bus_name = var.event_bus_name
  event_pattern  = jsonencode(var.event_pattern)

  tags = var.tags
}

resource "aws_cloudwatch_event_target" "this" {
  for_each = local.targets

  target_id      = each.key
  rule           = aws_cloudwatch_event_rule.this[0].name
  event_bus_name = var.event_bus_name

  arn      = each.value.arn
  role_arn = each.value.role_arn
  input    = each.value.input

  dynamic "retry_policy" {
    for_each = each.value.retry_policy == null ? [] : [each.value.retry_policy]
    content {
      maximum_event_age_in_seconds = retry_policy.value.maximum_event_age_in_seconds
      maximum_retry_attempts       = retry_policy.value.maximum_retry_attempts
    }
  }

  dynamic "dead_letter_config" {
    for_each = each.value.dead_letter_arn == null ? [] : [each.value.dead_letter_arn]
    content {
      arn = dead_letter_config.value
    }
  }
}

resource "aws_lambda_permission" "this" {
  for_each = { for k, t in local.targets : k => t if t.lambda_permission }

  statement_id  = coalesce(each.value.permission_statement_id, "AllowEventBridge-${var.name}")
  action        = "lambda:InvokeFunction"
  function_name = each.value.arn
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.this[0].arn
}
