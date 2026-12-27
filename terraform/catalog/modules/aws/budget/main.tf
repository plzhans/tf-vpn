resource "aws_budgets_budget" "this" {
  for_each = var.budgets

  name         = each.value.name
  budget_type  = each.value.budget_type
  limit_amount = each.value.limit_usd
  limit_unit   = each.value.limit_unit
  time_unit    = each.value.time_unit

  cost_types {
    include_credit = each.value.include_credits
  }

  dynamic "notification" {
    for_each = each.value.notifications
    content {
      notification_type          = notification.value.type
      comparison_operator        = notification.value.comparison_operator
      threshold                  = notification.value.threshold
      threshold_type             = notification.value.threshold_type
      subscriber_email_addresses = sensitive(notification.value.emails)
    }
  }

  tags = merge(var.tags, each.value.tags)
}
