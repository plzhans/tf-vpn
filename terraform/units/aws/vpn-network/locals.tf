locals {
  vpc_security_group = { for k, g in var.vpc_security_group : k => {
    name          = g.name
    description   = g.description
    vpc_id        = module.vpc["vpn"].vpc_id
    ingress_rules = g.ingress_rules
    egress_rules  = g.egress_rules
  } }

  az_letters = ["a", "b", "c", "d", "e", "f"]
  node_azs = sort([for az in distinct(flatten([for d in data.aws_ec2_instance_type_offerings.node : d.locations])) : az
    if contains(local.az_letters, trimprefix(az, var.region))
  ])

  # 노드 타입을 파는 AZ 전부에 서브넷: ASG 가 자리 있는 AZ 에 띄운다
  vpc = { for k, v in var.vpc : k => merge(v, {
    public_subnets = { for az in local.node_azs : trimprefix(az, var.region) => {
      name                    = "${v.public_subnet.name}-${upper(trimprefix(az, var.region))}"
      cidr                    = cidrsubnet(v.cidr, 3, index(local.az_letters, trimprefix(az, var.region)))
      az                      = az
      map_public_ip_on_launch = v.public_subnet.map_public_ip_on_launch
    } }
  }) }

  vpc_id = length(var.vpc) > 0 ? module.vpc["vpn"].vpc_id : null
  # 라우트 연결 뒤에 나오는 output (노드 부팅 때 apt-get)
  subnet_ids         = length(var.vpc) > 0 ? values(module.vpc["vpn"].public_subnet_ids) : []
  security_group_ids = { for k, g in module.vpc_security_group.security_groups : k => g.id }
}

data "aws_ec2_instance_type_offerings" "node" {
  for_each = toset(var.instance_type == null ? [] : [var.instance_type])

  location_type = "availability-zone"
  filter {
    name   = "instance-type"
    values = [each.key]
  }
}
