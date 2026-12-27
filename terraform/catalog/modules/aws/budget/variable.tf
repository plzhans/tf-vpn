variable "budgets" {
  description = "비용 예산. key = 논리 이름"
  type = map(object({
    name        = string
    budget_type = optional(string, "COST")
    limit_usd   = string
    limit_unit  = optional(string, "USD")
    time_unit   = optional(string, "MONTHLY")
    # true: 크레딧 차감 후 (실제 청구 기준)
    include_credits = optional(bool, true)
    notifications = list(object({
      type                = optional(string, "ACTUAL")
      threshold           = optional(number, 100)
      threshold_type      = optional(string, "PERCENTAGE")
      comparison_operator = optional(string, "GREATER_THAN")
      emails              = list(string)
    }))
    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for b in var.budgets : contains(["DAILY", "MONTHLY", "QUARTERLY", "ANNUALLY"], b.time_unit)])
    error_message = "time_unit 은 DAILY, MONTHLY, QUARTERLY, ANNUALLY 중 하나."
  }

  validation {
    condition = alltrue(flatten([for b in var.budgets : [
      for n in b.notifications : !(b.time_unit == "DAILY" && n.type == "FORECASTED")
    ]]))
    error_message = "DAILY 예산에는 FORECASTED 알림을 쓸 수 없다."
  }

  validation {
    condition     = alltrue([for b in var.budgets : can(tonumber(b.limit_usd)) && tonumber(b.limit_usd) > 0])
    error_message = "limit_usd 는 0 보다 큰 숫자여야 한다 (최저 0.01)."
  }

  validation {
    condition = alltrue(flatten([for b in var.budgets : [
      for n in b.notifications : contains(["ACTUAL", "FORECASTED"], n.type) && length(n.emails) > 0
    ]]))
    error_message = "notifications 의 type 은 ACTUAL / FORECASTED, emails 는 하나 이상."
  }
}

variable "tags" {
  description = "모든 항목에 붙일 공통 태그 (항목별 tags 와 합친다)"
  type        = map(string)
  default     = {}
  nullable    = false
}
