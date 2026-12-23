locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  prefix = local.env.name_prefix
  region = local.env.aws_main_region

  # ALB 처럼 AZ 2개를 요구하는 서비스용
  # NAT Gateway 는 비용(월 $30+) 때문에 안 둔다
  public_subnets = {
    a = "10.0.0.0/24"
    b = "10.0.1.0/24"
  }

  # VPN 말고 다른 서비스도 붙는 상시 VPC
  vpc = {
    main = {
      name                        = "${local.prefix}-VPC"
      cidr                        = "10.0.0.0/16"
      igw_name                    = "${local.prefix}-IGW"
      public_route_table_name     = "${local.prefix}-RTB-PUBLIC"
      default_security_group_name = "${local.prefix}-SG-DEFAULT-UNUSED"
      public_subnets = { for az, cidr in local.public_subnets : az => {
        name = "${local.prefix}-SBN-PUBLIC-${upper(az)}"
        cidr = cidr
        az   = "${local.region}${az}"
      } }
    }
  }
}
