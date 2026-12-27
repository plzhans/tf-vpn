include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  # 이 유닛 = 인스턴스 하나 (sg_*.hcl 한 장)
  security_group = read_terragrunt_config("${get_terragrunt_dir()}/${one(fileset(get_terragrunt_dir(), "sg_*.hcl"))}").locals.security_group
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/security-group"
}

exclude {
  if      = get_env("DESTROY_ALL", "false") != "true"
  actions = ["destroy"]
}

inputs = merge(local.security_group, {
  enabled = values.enabled
})
