locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  prefix   = local.env_vars.locals.prefix
  region   = local.env_vars.locals.aws_region

  subnet = {
    vpn-public-a = {
      name    = "${local.prefix}-sbn-vpn-public-a"
      vpc_key = "vpn" # vpc/vpc_*.hcl 의 key
      cidr    = "10.10.0.0/24"
      az      = "${local.region}a"
    }
  }
}
