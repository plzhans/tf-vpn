locals {
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals

  b      = local.account.budget
  period = upper(local.b.period)

  budget = local.b.limit_usd == "" ? {} : {
    cost = {
      name          = "BUDGET-${local.period}"
      time_unit     = local.period
      limit_usd     = local.b.limit_usd
      notifications = local.b.email == "" ? [] : [{ emails = [local.b.email] }]
    }
  }
}
