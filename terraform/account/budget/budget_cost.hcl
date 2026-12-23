locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  b      = try(local.env.budget, {})
  period = upper(lookup(local.b, "period", ""))
  limit  = lookup(local.b, "limit_usd", "")
  email  = lookup(local.b, "email", "")

  budget = local.limit == "" ? {} : {
    cost = {
      name          = "${local.env.name_prefix}-BUDGET-${local.period}"
      time_unit     = local.period
      limit_usd     = local.limit
      notifications = local.email == "" ? [] : [{ emails = [local.email] }]
    }
  }
}
