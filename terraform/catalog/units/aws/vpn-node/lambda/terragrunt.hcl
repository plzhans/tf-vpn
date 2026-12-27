include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  # 이 유닛 = 인스턴스 하나 (lambda_*.hcl 한 장)
  lambda = read_terragrunt_config("${get_terragrunt_dir()}/${one(fileset(get_terragrunt_dir(), "lambda_*.hcl"))}").locals.lambda
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/lambda-function"
}

exclude {
  if      = values.skip && contains(["plan", "apply", "refresh", "import"], get_terraform_command())
  actions = ["all"]
}

inputs = merge(local.lambda, {
  enabled            = values.enabled
  log_group_name     = values.log_group_name
  log_retention_days = values.log_retention_days
})
