locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  prefix   = local.env_vars.locals.prefix

  igw = {
    vpn = {
      name    = "${local.prefix}-igw-vpn"
      vpc_key = "vpn" # vpc/vpc_*.hcl 의 key
    }
  }
}
