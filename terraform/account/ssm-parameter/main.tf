module "parameter" {
  source = "../../../../../modules/aws/ssm-parameter"

  parameters = var.parameters
}
