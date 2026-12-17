# ---------------------------------------------------------
# VPN 노드: WireGuard VPN 서버 한 벌 (nodes 의 key 마다. 한 리전 = provider 하나 안에서)
#   network  : vpc → subnet → igw → rtb (create = true 일 때만 생성, 아니면 기존 vpc_id / subnet_id)
#   instance : sg → ec2(+ IAM 역할, WireGuard userdata) → eip(연결)
#   - 설정도 nodes[*].network / nodes[*].instance 로 나뉜다
#   - provider(리전)는 호출하는 쪽에서 넘긴다
#   - VPN 과 관계없는 노드는 이 모듈에 넣지 말고 따로 만든다
# ---------------------------------------------------------
module "network" {
  source = "./network"

  networks = { for k, n in var.nodes : k => merge(n.network, {
    name = "${n.name_prefix}-vpc-${k}" # 새로 만들 VPC 이름 (네트워크 리소스 이름의 접두사)
  }) }
  tags = var.tags
}

module "instance" {
  source = "./instance"

  instances = { for k, n in var.nodes : k => merge(n.instance, {
    name_prefix      = n.name_prefix
    vpc_id           = module.network.networks[k].vpc_id
    vpc_cidr         = module.network.networks[k].vpc_cidr
    subnet_id        = module.network.networks[k].subnet_id
    parameter_prefix = n.parameter_prefix
    parameter_region = n.parameter_region
  }) }
  tags = var.tags
}
