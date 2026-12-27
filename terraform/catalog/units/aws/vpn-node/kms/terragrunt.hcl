include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  keys = merge([
    for file in fileset(get_terragrunt_dir(), "kms_*.hcl") :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.keys
  ]...)
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/kms"
}

# 남는 로그 그룹이 이 키로 암호화돼 있다
exclude {
  if      = get_env("DESTROY_ALL", "false") != "true"
  actions = ["destroy"]
}

inputs = {
  keys = values.enabled ? local.keys : {}
}
