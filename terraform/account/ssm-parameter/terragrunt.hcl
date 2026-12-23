include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

# 매일 destroy 해도 남긴다 (서버 키, 노드 없이 기기 등록)
# 지우려면 scripts/delete-ssm-parameters.sh
exclude {
  if      = true
  actions = ["destroy"]
}

locals {
  conf = read_terragrunt_config("${get_terragrunt_dir()}/conf.hcl").locals

  # key 가 파일 사이에 겹치면 뒤 파일이 조용히 덮어쓴다
  parameter_files = fileset(get_terragrunt_dir(), "ssm_*.hcl")
  parameters = merge([
    for file in local.parameter_files :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals.parameter
  ]...)
}

terraform {
  after_hook "server_public_key" {
    commands = ["apply"]
    execute = [
      "${get_repo_root()}/scripts/server-public-key.sh",
      "--non-interactive",
      "--prefix", local.conf.env.prefix,
      "--env", local.conf.env.env,
      "--region", local.conf.env.aws_main_region,
    ]
  }
}

inputs = {
  parameters = local.parameters
}
