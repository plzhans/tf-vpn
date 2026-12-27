include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  role_files = fileset(get_terragrunt_dir(), "iam_*.hcl")
  roles = merge([
    for file in local.role_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.role
  ]...)
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/iam-service-linked-role"
}

# 매일 destroy 해도 남긴다. 계정에 하나뿐이라 노드를 다시 올릴 때도 그대로 쓴다
exclude {
  if      = get_env("DESTROY_ALL", "false") != "true"
  actions = ["destroy"]
}

inputs = {
  roles = local.roles
}
