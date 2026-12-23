locals {
  endpoints = { for k, i in var.ec2_asg : k => { ip = module.eip.eips[k].public_ip, port = i.wireguard.port, number = i.number } }
  nodes = { for k, i in var.ec2_asg : k => merge(i.wireguard, {
    subnet_ids        = i.subnet_ids
    security_group_id = i.security_group_ids[0]
    log_group_name    = try(module.cloudwatch.log_groups[k].name, null)
    role_name         = module.ec2_asg.groups[k].role_name
    asg_name          = module.ec2_asg.groups[k].name
    public_ip         = module.eip.eips[k].public_ip
    endpoint          = "${module.eip.eips[k].public_ip}:${i.wireguard.port}"
  }) }
}
