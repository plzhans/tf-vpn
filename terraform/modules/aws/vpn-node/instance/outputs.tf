output "instances" {
  description = "key → { security_group_id, log_group_name, role_name, instance_id, public_ip, endpoint, client_dns, client_address, server_public_key_parameter }"
  value = { for k, n in var.instances : k => {
    security_group_id = module.sg.security_groups[k].id
    log_group_name    = try(module.log_group.log_groups[k].name, null) # CloudWatch 로그 그룹 (cloudwatch_agent 끄면 null)
    role_name         = module.ec2.instances[k].role_name              # EC2 IAM 역할
    instance_id       = module.ec2.instances[k].id
    public_ip         = module.eip.eips[k].public_ip                          # VPN 접속 주소 (EIP)
    endpoint          = "${module.eip.eips[k].public_ip}:${n.wireguard.port}" # 클라이언트 설정의 Endpoint
    client_dns        = local.nodes[k].client_dns                             # 클라이언트 설정의 DNS

    # 클라이언트 설정의 Address (<host> = clients 파라미터의 host)
    client_address = "${trimsuffix(cidrhost(n.wireguard.tunnel_cidr, 0), "0")}<host>/32"

    # 서버 공개키가 저장된 SSM 파라미터 (클라이언트 설정의 PublicKey)
    server_public_key_parameter = "${n.parameter_prefix}/server/public-key"
  } }
}
