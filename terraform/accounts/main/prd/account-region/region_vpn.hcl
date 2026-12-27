locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # vpn.regions 전부. opt-in 이 아닌 리전은 모듈이 거른다
  region = { for r in keys(local.env.vpn.regions) : r => { region_name = r } }
}
