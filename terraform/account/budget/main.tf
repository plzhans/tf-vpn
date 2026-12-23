module "budget" {
  source = "../../../../../modules/aws/budget"

  budgets = var.budgets
}
