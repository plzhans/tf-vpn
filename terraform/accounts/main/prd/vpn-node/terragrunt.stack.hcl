locals {
  deployed = read_terragrunt_config("${get_terragrunt_dir()}/deployed_regions.hcl").locals
}

# 켜기는 env.hcl vpn.regions. 빠진 리전은 리소스가 남은 동안 stack 이 남아 apply 가 지운다
stack "region" {
  expansion {
    for_each = local.deployed.stack_regions
  }

  source = "${find_in_parent_folders("catalog/stacks")}/vpn-node"
  path   = each.key

  values = {
    region     = each.key
    short_code = each.value.short_code
    octet      = each.value.octet
  }
}
