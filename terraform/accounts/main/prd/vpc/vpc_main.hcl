locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  region = local.env.aws_main_region
  prefix = local.env.name_prefix

  # VPN 말고 다른 서비스도 붙는 상시 VPC
  vpc = {
    name                        = "${local.prefix}-VPC"
    cidr                        = "10.0.0.0/16"
    igw_name                    = "${local.prefix}-IGW"
    public_route_table_name     = "${local.prefix}-RTB-PUBLIC"
    default_security_group_name = "${local.prefix}-SG-DEFAULT-UNUSED"
    # ALB 처럼 AZ 2개를 요구하는 서비스용
    # NAT Gateway 는 비용(월 $30+) 때문에 안 둔다
    public_subnets = { for az, cidr in { a = "10.0.0.0/24", b = "10.0.1.0/24" } : az => {
      name = "${local.prefix}-SBN-PUBLIC-${upper(az)}"
      cidr = cidr
      az   = "${local.region}${az}"
    } }

    flow_log = {
      enabled        = local.env.vpc_flow_logs_enabled
      name           = "${local.prefix}-VPC-FLOW-LOG"
      log_group_name = "/${local.prefix}/VPC"
      role_name      = "${local.prefix}-VPC-FLOW-LOG-ROLE"
      retention_days = try(local.env.vpc_flow_logs.retention_days, 0)
      traffic_type   = try(local.env.vpc_flow_logs.traffic_type, "ALL")
    }
  }
}
