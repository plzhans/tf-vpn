output "nodes" {
  description = "key → { vpc_id, subnet_id, security_group_id, log_group_name, role_name, instance_id, public_ip, endpoint, client_dns, client_address, server_public_key_parameter }"
  value = { for k, n in var.nodes : k => merge(
    {
      vpc_id    = module.network.networks[k].vpc_id
      subnet_id = module.network.networks[k].subnet_id
    },
    module.instance.instances[k],
  ) }
}
