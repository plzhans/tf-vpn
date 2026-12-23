locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  env      = read_terragrunt_config("${local.root_dir}/env.hcl").locals

  # 켠 VPN 리전 전부. opt-in 이 아닌 리전은 main.tf 가 거른다
  account_region = { for r in keys(local.env.vpn.regions) : r => { region_name = r } }
}
