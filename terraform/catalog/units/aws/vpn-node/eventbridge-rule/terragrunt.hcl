include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  # 이 유닛 = 인스턴스 하나 (eventbridge_*.hcl 한 장)
  eventbridge_rule = read_terragrunt_config("${get_terragrunt_dir()}/${one(fileset(get_terragrunt_dir(), "eventbridge_*.hcl"))}").locals.eventbridge_rule
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/eventbridge-rule"
}

exclude {
  if      = values.skip && contains(["plan", "apply", "refresh", "import"], get_terraform_command())
  actions = ["all"]
}

# targets = stack dependency (node_deregister 함수)
inputs = merge(local.eventbridge_rule, {
  enabled = values.enabled
})
