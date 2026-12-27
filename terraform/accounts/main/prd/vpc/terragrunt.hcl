include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  vpc = read_terragrunt_config("${get_terragrunt_dir()}/vpc_main.hcl").locals.vpc
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/vpc"
}

dependency "kms" {
  config_path  = "${dirname(find_in_parent_folders("env.hcl"))}/kms"
  skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

  mock_outputs                            = { key_arns = {} }
  mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
}

# 무료라 평소 destroy 에서는 남긴다
exclude {
  if      = get_env("DESTROY_ALL", "false") != "true"
  actions = ["destroy"]
}

inputs = merge(local.vpc, {
  flow_log = merge(local.vpc.flow_log, {
    kms_key_arn = lookup(dependency.kms.outputs.key_arns, "LOGS", null)
  })
})
