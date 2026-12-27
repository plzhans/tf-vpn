include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  account_dir = dirname(find_in_parent_folders("account.hcl"))
  env_dir     = basename(dirname(find_in_parent_folders("env.hcl")))

  # 이 유닛 = 인스턴스 하나 (ec2_*.hcl 한 장)
  ec2 = read_terragrunt_config("${get_terragrunt_dir()}/${one(fileset(get_terragrunt_dir(), "ec2_*.hcl"))}").locals.ec2
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/ec2-asg"
}

exclude {
  if      = values.skip && contains(["plan", "apply", "refresh", "import"], get_terraform_command())
  actions = ["all"]
}

# 서버 키와 서비스 연결 역할이 노드 첫 부팅 전에 있어야 한다
dependencies {
  paths = [
    "${local.account_dir}/_global/iam",
    "${local.account_dir}/${local.env_dir}/ssm-parameter",
  ]
}

inputs = merge(local.ec2, {
  enabled = values.enabled
})
