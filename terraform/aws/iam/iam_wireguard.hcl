locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  prefix   = local.env_vars.locals.prefix

  role = {
    wireguard = {
      name                 = "${local.prefix}-role-wireguard"
      description          = "WireGuard EC2 (Session Manager)"
      assume_role_services = ["ec2.amazonaws.com"]
      managed_policy_arns = [
        "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore", # SSH 없이 Session Manager 접속
      ]
    }
  }

  instance_profile = {
    wireguard = {
      name     = "${local.prefix}-profile-wireguard"
      role_key = "wireguard" # 위 role 의 key
    }
  }
}
