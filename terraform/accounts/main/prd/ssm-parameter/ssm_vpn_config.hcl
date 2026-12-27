locals {
  conf = read_terragrunt_config("${get_terragrunt_dir()}/conf.hcl").locals

  parameter = {
    default-region = {
      name        = "${local.conf.path}/CONFIG/DEFAULT-REGION"
      description = "Default VPN region for new devices (main region)"
      value       = local.conf.env.aws_main_region
    }
  }
}
