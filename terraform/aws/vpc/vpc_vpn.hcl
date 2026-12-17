locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  prefix   = local.env_vars.locals.prefix

  vpc = {
    vpn = {
      name = "${local.prefix}-vpc-vpn"
      cidr = "10.10.0.0/16"
    }
  }
}
