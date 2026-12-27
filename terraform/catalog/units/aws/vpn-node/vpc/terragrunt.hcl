include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

locals {
  # 이 유닛 = 인스턴스 하나 (vpc_*.hcl 한 장)
  conf    = read_terragrunt_config("${get_terragrunt_dir()}/${one(fileset(get_terragrunt_dir(), "vpc_*.hcl"))}").locals
  letters = split("", "abcdefghijklmnopqrstuvwxyz")
}

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/vpc"
}

# 무료라 노드를 지워도 남긴다. 다시 켤 때 그대로 쓴다
exclude {
  if      = get_env("DESTROY_ALL", "false") != "true"
  actions = ["destroy"]
}

inputs = merge(local.conf.vpc, {
  enabled = values.enabled

  flow_log = merge(local.conf.vpc.flow_log, {
    kms_key_arn = lookup(dependency.kms.outputs.key_arns, "LOGS", null)
  })

  # AZ 마다 /24 를 /27 8개로 나눈 것 중 AZ 글자 순서 번째 (a~h)
  # azs = stack dependency (availability-zones 유닛)
  public_subnets = { for az in dependency.azs.outputs.names : substr(az, -1, 1) => {
    name = "${local.conf.subnet_name_prefix}${upper(substr(az, -1, 1))}"
    cidr = cidrsubnet(values.cidr, 3, index(local.letters, substr(az, -1, 1)))
    az   = az
  } }
})
