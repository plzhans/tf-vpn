# ---------------------------------------------------------
# VPN 노드 - 인스턴스: sg → ec2(+ IAM 역할, WireGuard userdata) → eip(연결) (instances 의 key 마다)
#   - 네트워크(vpc_id, subnet_id)는 network 모듈이나 기존 값을 받는다
#   - 기본 모듈(../../ec2 등)을 조합한다. IAM 역할은 ec2 모듈이 만든다
# ---------------------------------------------------------
locals {
  region     = data.aws_region.current.region
  account_id = data.aws_caller_identity.current.account_id

  nodes = { for k, n in var.instances : k => {
    # 이름: <접두사>-<종류>-<key>. IAM(ec2 역할)은 글로벌이라 EC2 이름에 리전을 넣는다
    sg_name  = "${n.name_prefix}-sg-${k}"
    ec2_name = "${n.name_prefix}-ec2-${k}-${local.region}"
    eip_name = "${n.name_prefix}-eip-${k}"

    # 클라이언트 DNS: 지정이 없으면 VPC 의 AWS DNS (VPC 대역 .2). 터널 → 서버 NAT → VPC DNS 로 가서 AWS 밖으로 안 나간다
    client_dns = coalesce(n.wireguard.client_dns, cidrhost(n.vpc_cidr, 2))

    # WireGuard 키 (SSM Parameter Store, 기본 리전)
    param_arn = "arn:aws:ssm:${n.parameter_region}:${local.account_id}:parameter${n.parameter_prefix}"
  } }
}

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# WireGuard(UDP) 만 연다. SSH 는 열지 않는다 (접속은 SSM Session Manager)
module "sg" {
  source = "../../security-group"

  security_groups = { for k, n in var.instances : k => {
    name        = local.nodes[k].sg_name
    description = "WireGuard VPN server"
    vpc_id      = n.vpc_id

    ingress_rules = [for cidr in n.wireguard_ingress_cidrs : {
      description = "WireGuard"
      ip_protocol = "udp"
      from_port   = n.wireguard.port
      to_port     = n.wireguard.port
      cidr_ipv4   = cidr
    }]

    egress_rules = [
      { description = "All outbound", ip_protocol = "-1", cidr_ipv4 = "0.0.0.0/0" },
    ]
  } }
  tags = var.tags
}

# CloudWatch Agent 로그 (user-data, wg-sync). cloudwatch_agent.enabled 인 노드만, 노드 리전에 만든다
module "log_group" {
  source = "../../cloudwatch-log-group"

  log_groups = { for k, n in var.instances : k => {
    name              = n.cloudwatch_agent.log_group_name
    retention_in_days = n.cloudwatch_agent.log_retention_days
  } if n.cloudwatch_agent.enabled }
  tags = var.tags
}

# EC2 + IAM 역할 (<EC2 이름>-role 은 ec2 모듈이 만든다)
module "ec2" {
  source = "../../ec2"

  instances = { for k, n in var.instances : k => {
    name               = local.nodes[k].ec2_name
    ami_ssm_parameter  = n.ami_ssm_parameter
    instance_type      = n.instance_type
    subnet_id          = n.subnet_id
    security_group_ids = [module.sg.security_groups[k].id]
    stop_protection    = true # 실수로 중지해 VPN 이 끊기지 않게 (종료 / destroy 는 막지 않는다)

    iam = {
      managed_policy_arns = concat(
        ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"],                                  # SSH 없이 Session Manager 접속
        n.cloudwatch_agent.enabled ? ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"] : [], # CloudWatch Agent (지표, 로그)
      )

      # server/*  : 서버 키 읽기 / 쓰기 (모든 리전 공용, 처음 뜬 노드가 생성)
      # clients/* : 클라이언트 공개키 목록 읽기
      inline_policies = {
        wireguard-keys = jsonencode({
          Version = "2012-10-17"
          Statement = [
            {
              Effect   = "Allow"
              Action   = ["ssm:GetParameter", "ssm:PutParameter"]
              Resource = "${local.nodes[k].param_arn}/server/*"
            },
            {
              Effect   = "Allow"
              Action   = ["ssm:GetParametersByPath"]
              Resource = ["${local.nodes[k].param_arn}/clients", "${local.nodes[k].param_arn}/clients/*"]
            },
          ]
        })
      }
    }

    user_data = templatefile("${path.module}/templates/wireguard.sh.tftpl", {
      NODE_REGION       = local.region
      PARAM_REGION      = n.parameter_region
      WG_PARAM_PATH     = n.parameter_prefix
      WG_PORT           = n.wireguard.port
      WG_TUNNEL_CIDR    = n.wireguard.tunnel_cidr
      WG_SERVER_ADDRESS = "${cidrhost(n.wireguard.tunnel_cidr, 1)}/${split("/", n.wireguard.tunnel_cidr)[1]}"
      CWAGENT_ENABLED   = n.cloudwatch_agent.enabled
      CWAGENT_LOG_GROUP = n.cloudwatch_agent.enabled ? module.log_group.log_groups[k].name : ""
    })
  } }
  tags = var.tags
}

# EIP 를 EC2 에 붙인다. 연결이 분리된 리소스라 인스턴스를 다시 만들어도 IP 가 유지된다
module "eip" {
  source = "../../eip"

  eips = { for k, n in var.instances : k => {
    name        = local.nodes[k].eip_name
    instance_id = module.ec2.instances[k].id
  } }
  tags = var.tags
}
