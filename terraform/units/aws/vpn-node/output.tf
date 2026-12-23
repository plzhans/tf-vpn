output "endpoints" {
  description = "클라이언트 Endpoint: 노드 key → { ip (EIP), port, number (노드 번호) }. egress 를 안 켠 리전은 빈 map"
  value       = local.endpoints
}

output "nodes" {
  description = "노드 key → { subnet_ids, tunnel_cidr, security_group_id, log_group_name, role_name, asg_name, public_ip, port, endpoint, client_dns, client_address, client_allowed_ips, server_public_key_parameter }"
  value       = local.nodes
}
