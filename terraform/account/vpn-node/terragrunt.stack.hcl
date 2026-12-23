locals {
  com = read_terragrunt_config(find_in_parent_folders("com.hcl")).locals
}

# 리전마다 유닛 하나 (.terragrunt-stack/<리전>). 켜기는 env.hcl vpn.regions.<리전>.egress.enabled
unit "node" {
  expansion {
    for_each = local.com.aws_regions
  }

  source = "${dirname(find_in_parent_folders("com.hcl"))}/units/aws/vpn-node"
  path   = each.key
}
