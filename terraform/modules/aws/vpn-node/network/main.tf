# ---------------------------------------------------------
# VPN 노드 - 네트워크: vpc → subnet → igw → rtb (networks 의 key 마다)
#   - create = true 일 때만 새로 만든다. 아니면 기존 vpc_id / subnet_id 를 쓴다
#       create = true        : vpc, subnet, igw, rtb 를 모두 만든다
#       vpc_id 만            : 기존 VPC 에 서브넷 + 라우트 테이블을 만든다 (VPC 에 붙은 IGW 를 쓴다)
#       subnet_id (+ vpc_id) : 기존 서브넷을 그대로 쓴다 (vpc_id 를 같이 주면 서브넷의 VPC 와 같아야 함)
#   - 이름은 VPC 이름을 접두사로 맞춘다: <vpc>, <vpc>-igw, <vpc>-sbn-public, <vpc>-rtb-public
#       기존 VPC 면 그 VPC 의 Name 태그 (없으면 name)
#   - 기본 모듈(../../vpc 등)을 조합한다
# ---------------------------------------------------------
locals {
  create_vpc      = { for k, n in var.networks : k => n if n.create }
  create_subnet   = { for k, n in var.networks : k => n if n.subnet_id == null }
  existing_subnet = { for k, n in var.networks : k => n if n.subnet_id != null }
  existing_vpc    = { for k, n in var.networks : k => n if !n.create }
  existing_igw    = { for k, n in var.networks : k => n if !n.create && n.subnet_id == null }

  vpc_name = { for k, n in var.networks : k =>
    n.create ? n.name : coalesce(try(data.aws_vpc.existing[k].tags.Name, null), n.name)
  }

  vpc_id = { for k, n in var.networks : k => (
    n.subnet_id != null ? data.aws_subnet.existing[k].vpc_id :
    n.create ? module.vpc.vpcs[k].id : n.vpc_id
  ) }

  subnet_id = { for k, n in var.networks : k => n.subnet_id == null ? module.subnet.subnets[k].id : n.subnet_id }

  vpc_cidr = { for k, n in var.networks : k => n.create ? module.vpc.vpcs[k].cidr_block : data.aws_vpc.existing[k].cidr_block }
}

# 기존 VPC 의 대역 (AWS DNS 주소 계산용), 이름
data "aws_vpc" "existing" {
  for_each = local.existing_vpc

  id = each.value.subnet_id != null ? data.aws_subnet.existing[each.key].vpc_id : each.value.vpc_id
}

# 기존 서브넷 (VPC ID 를 여기서 얻는다)
data "aws_subnet" "existing" {
  for_each = local.existing_subnet

  id = each.value.subnet_id

  lifecycle {
    postcondition {
      condition     = each.value.vpc_id == null || self.vpc_id == each.value.vpc_id
      error_message = "[${each.key}] subnet_id(${each.value.subnet_id}) 의 VPC(${self.vpc_id}) 가 입력한 vpc_id(${coalesce(each.value.vpc_id, "-")}) 와 다르다."
    }
  }
}

# 기존 VPC 에 붙은 IGW
data "aws_internet_gateway" "existing" {
  for_each = local.existing_igw

  filter {
    name   = "attachment.vpc-id"
    values = [each.value.vpc_id]
  }
}

module "vpc" {
  source = "../../vpc"

  vpcs = { for k, n in local.create_vpc : k => { name = n.name, cidr = n.vpc_cidr } }
  tags = var.tags
}

module "igw" {
  source = "../../internet-gateway"

  internet_gateways = { for k, n in local.create_vpc : k => {
    name   = "${local.vpc_name[k]}-igw"
    vpc_id = module.vpc.vpcs[k].id
  } }
  tags = var.tags
}

module "subnet" {
  source = "../../subnet"

  subnets = { for k, n in local.create_subnet : k => {
    name                    = "${local.vpc_name[k]}-sbn-public"
    vpc_id                  = local.vpc_id[k]
    cidr                    = n.subnet_cidr
    az                      = n.az
    map_public_ip_on_launch = false # 공인 IP 는 EIP
  } }
  tags = var.tags
}

module "rtb" {
  source = "../../route-table"

  route_tables = { for k, n in local.create_subnet : k => {
    name       = "${local.vpc_name[k]}-rtb-public"
    vpc_id     = local.vpc_id[k]
    subnet_ids = { public = module.subnet.subnets[k].id }
    routes = [{
      destination_cidr_block = "0.0.0.0/0"
      gateway_id             = n.create ? module.igw.internet_gateways[k].id : data.aws_internet_gateway.existing[k].id
    }]
  } }
  tags = var.tags
}
