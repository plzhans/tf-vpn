include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

# 매일 destroy 해도 남긴다. 계정에 하나뿐이라 노드를 다시 올릴 때도 그대로 쓴다
exclude {
  if      = get_env("DESTROY_ALL", "false") != "true"
  actions = ["destroy"]
}

locals {
  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  service_linked_role_files = fileset(get_terragrunt_dir(), "iam_*.hcl")
  service_linked_roles = merge([
    for file in local.service_linked_role_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.service_linked_role
  ]...)
}

inputs = {
  service_linked_roles = local.service_linked_roles
}
