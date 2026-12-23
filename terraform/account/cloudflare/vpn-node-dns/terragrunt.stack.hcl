locals {
  com = read_terragrunt_config(find_in_parent_folders("com.hcl")).locals
}

# 리전마다 유닛 하나 (.terragrunt-stack/<리전>), 같은 리전 vpn-node 유닛을 따른다
unit "dns" {
  expansion {
    for_each = local.com.aws_regions
  }

  source = "${dirname(find_in_parent_folders("com.hcl"))}/units/cloudflare/vpn-node-dns"
  path   = each.key
}
