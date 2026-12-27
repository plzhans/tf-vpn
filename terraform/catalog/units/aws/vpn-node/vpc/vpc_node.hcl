locals {
  vpc = {
    name                        = "${values.name_prefix}-VPC-${values.name_suffix}"
    cidr                        = values.cidr
    igw_name                    = "${values.name_prefix}-IGW-${values.name_suffix}"
    public_route_table_name     = "${values.name_prefix}-RTB-${values.name_suffix}-PUBLIC"
    default_security_group_name = "${values.name_prefix}-SG-${values.name_suffix}-DEFAULT-UNUSED"

    flow_log = {
      enabled        = values.flow_log_enabled
      name           = "${values.name_prefix}-VPC-${values.name_suffix}-FLOW-LOG"
      log_group_name = values.flow_log_group_name
      role_name      = "${values.name_prefix}-VPC-${values.name_suffix}-FLOW-LOG-ROLE"
      retention_days = values.flow_log_retention_days
      traffic_type   = values.flow_log_traffic_type
    }
  }

  subnet_name_prefix = "${values.name_prefix}-SBN-${values.name_suffix}-PUBLIC-"
}
