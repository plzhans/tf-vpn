locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  prefix   = local.env_vars.locals.prefix

  # EC2 와 분리된 유닛이라 인스턴스를 다시 만들어도 IP 가 유지된다
  eip = {
    wireguard = {
      name = "${local.prefix}-eip-wireguard"
    }
  }
}
