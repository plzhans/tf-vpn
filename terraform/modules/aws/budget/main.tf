resource "aws_budgets_budget" "this" {
  for_each = var.budgets

  name         = each.value.name
  budget_type  = "COST"
  limit_amount = each.value.limit_usd
  limit_unit   = "USD"
  time_unit    = each.value.time_unit

  cost_types {
    include_credit = each.value.include_credits
  }

  dynamic "notification" {
    for_each = each.value.notifications
    content {
      notification_type          = notification.value.type
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value.threshold
      threshold_type             = "PERCENTAGE"
      subscriber_email_addresses = notification.value.emails
    }
  }

  tags = merge(var.tags, each.value.tags)
}
