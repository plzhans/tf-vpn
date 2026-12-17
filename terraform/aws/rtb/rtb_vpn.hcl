locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  prefix   = local.env_vars.locals.prefix

  rtb = {
    vpn-public = {
      name        = "${local.prefix}-rtb-vpn-public"
      vpc_key     = "vpn"            # vpc/vpc_*.hcl 의 key
      subnet_keys = ["vpn-public-a"] # subnet/subnet_*.hcl 의 key

      routes = [
        { destination_cidr_block = "0.0.0.0/0", igw_key = "vpn" }, # igw/igw_*.hcl 의 key
      ]
    }
  }
}
