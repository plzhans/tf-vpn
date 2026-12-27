# SSH 는 안 연다 (접속은 SSM Session Manager)
locals {
  security_group = {
    name        = "${values.name_prefix}-SG-${values.name_suffix}"
    description = "WireGuard VPN server"

    # 클라이언트 위치를 몰라 전체
    ingress_rules = {
      "IN-UDP-${values.wireguard_port}" = {
        description = "WireGuard"
        ip_protocol = "udp"
        from_port   = values.wireguard_port
        to_port     = values.wireguard_port
        cidr_ipv4   = "0.0.0.0/0"
      }
    }

    # 노드가 클라이언트 트래픽을 인터넷으로 내보낸다
    egress_rules = {
      OUT-ALL = {
        description = "All outbound"
        ip_protocol = "-1"
        cidr_ipv4   = "0.0.0.0/0"
      }
    }
  }
}
