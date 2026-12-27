include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  parameter_files = fileset(get_terragrunt_dir(), "ssm_*.hcl")
  parameters = merge([
    for file in local.parameter_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.parameter
  ]...)
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/ssm-parameter"

  after_hook "server_public_key" {
    commands = ["apply"]
    execute = [
      "${get_repo_root()}/scripts/server-public-key.sh",
      "--non-interactive",
      "--prefix", local.env.prefix,
      "--env", local.env.env,
      "--region", local.env.aws_main_region,
    ]
  }
}

# 매일 destroy 해도 남긴다 (서버 키, 노드 없이 기기 등록)
# 지우려면 scripts/destroy-all-ssm-parameters.sh
exclude {
  if      = true
  actions = ["destroy"]
}

inputs = {
  parameters = local.parameters
}
