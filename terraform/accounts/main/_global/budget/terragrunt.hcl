include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  budget_files = fileset(get_terragrunt_dir(), "budget_*.hcl")
  budgets = merge([
    for file in local.budget_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.budget
  ]...)
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/budget"
}

# 매일 destroy 해도 비용 알림은 남긴다
exclude {
  if      = get_env("DESTROY_ALL", "false") != "true"
  actions = ["destroy"]
}

inputs = {
  budgets = local.budgets
}
