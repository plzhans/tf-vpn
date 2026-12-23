variable "budgets" {
  description = "비용 예산. budget_*.hcl 의 locals.budget 을 합친 것. env.hcl budget.limit_usd 가 비면 {}, BUDGET_EMAIL 이 비면 notifications = []"
  type = map(object({
    name            = string
    limit_usd       = string
    time_unit       = optional(string, "MONTHLY")
    include_credits = optional(bool, true)
    notifications = list(object({
      type      = optional(string, "ACTUAL")
      threshold = optional(number, 100)
      emails    = list(string)
    }))
    tags = optional(map(string), {})
  }))
}
