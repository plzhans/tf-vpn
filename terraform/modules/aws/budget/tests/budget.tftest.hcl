mock_provider "aws" {}

variables {
  budgets = {
    monthly = {
      name      = "T-MONTHLY"
      limit_usd = "0.01"
      notifications = [
        { emails = ["a@example.com"] },
        { type = "FORECASTED", threshold = 80, emails = ["a@example.com"] },
      ]
    }
  }
}

run "notifications" {
  command = plan

  assert {
    condition     = aws_budgets_budget.this["monthly"].limit_amount == "0.01"
    error_message = "limit 은 문자열 그대로"
  }
  assert {
    condition     = length(aws_budgets_budget.this["monthly"].notification) == 2
    error_message = "알림마다 notification 블록"
  }
  assert {
    condition     = toset([for n in aws_budgets_budget.this["monthly"].notification : n.notification_type]) == toset(["ACTUAL", "FORECASTED"])
    error_message = "type 기본값 ACTUAL"
  }
  assert {
    condition     = aws_budgets_budget.this["monthly"].cost_types[0].include_credit == true
    error_message = "기본은 크레딧을 뺀 실제 청구 기준"
  }
}

run "empty" {
  command = plan

  variables {
    budgets = {}
  }

  assert {
    condition     = length(aws_budgets_budget.this) == 0
    error_message = "빈 map 이면 만들지 않는다"
  }
}

run "without_notifications" {
  command = plan

  variables {
    budgets = { quiet = { name = "Q", limit_usd = "0.01", notifications = [] } }
  }

  assert {
    condition     = length(aws_budgets_budget.this["quiet"].notification) == 0
    error_message = "알림 없이 예산만"
  }
}

run "invalid_time_unit" {
  command = plan

  variables {
    budgets = { bad = { name = "B", limit_usd = "1", time_unit = "WEEKLY", notifications = [] } }
  }

  expect_failures = [var.budgets]
}

run "daily_forecast" {
  command = plan

  variables {
    budgets = { bad = { name = "B", limit_usd = "1", time_unit = "DAILY", notifications = [{ type = "FORECASTED", emails = ["a@example.com"] }] } }
  }

  expect_failures = [var.budgets]
}

run "zero_limit" {
  command = plan

  variables {
    budgets = { bad = { name = "B", limit_usd = "0", notifications = [{ emails = ["a@example.com"] }] } }
  }

  expect_failures = [var.budgets]
}

run "no_email" {
  command = plan

  variables {
    budgets = { bad = { name = "B", limit_usd = "1", notifications = [{ emails = [] }] } }
  }

  expect_failures = [var.budgets]
}
