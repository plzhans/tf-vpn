output "budgets" {
  description = "key → { name, arn }"
  value       = { for k, v in aws_budgets_budget.this : k => { name = v.name, arn = v.arn } }
}
