output "budgets" {
  description = "생성된 예산 (key → name, arn)"
  value       = module.budget.budgets
}
