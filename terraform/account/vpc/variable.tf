variable "vpcs" {
  description = "VPC. key = 논리 이름. vpc_*.hcl 의 locals.vpc 를 합친 것"
  type = map(object({
    name                        = string
    cidr                        = string
    igw_name                    = string
    public_route_table_name     = string
    default_security_group_name = string
    public_subnets              = map(object({ name = string, cidr = string, az = string }))
  }))
}
