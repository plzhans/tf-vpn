locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))
  env      = read_terragrunt_config("${local.root_dir}/env.hcl").locals

  conf        = read_terragrunt_config("${local.root_dir}/vpn-node/node_config.hcl").locals
  node_region = basename(get_original_terragrunt_dir())
  node        = local.conf.regions[local.node_region]
  cw          = local.conf.cloudwatch
  tpl         = "${local.root_dir}/vpn-node/templates"

  # 템플릿 렌더링 없이 그대로 들어간다
  node_files = {
    "/usr/local/sbin/wg-sync"              = "wg-sync.sh"
    "/usr/local/lib/wg-node/wg-peers.py"   = "wg-peers.py"
    "/usr/local/lib/wg-node/wg0.interface" = "wg0.interface"
    "/etc/systemd/system/wg-sync.service"  = "wg-sync.service"
    "/etc/systemd/system/wg-sync.timer"    = "wg-sync.timer"
  }

  # 그룹은 Terraform 이 만든다
  # (agent 가 만들면 보관 기한 없이 destroy 후에도 남는다)
  cwagent = jsondecode(file("${local.tpl}/cloudwatch-agent.json"))
  cwagent_config = jsonencode(merge(local.cwagent, {
    logs = { logs_collected = { files = { collect_list = [
      for f in local.cwagent.logs.logs_collected.files.collect_list : merge(f, { log_group_name = local.cw.log_group_name })
    ] } } }
  }))

  param_arn = "arn:aws:ssm:${local.env.aws_main_region}:${local.env.aws_account_id}:parameter${local.conf.wireguard_parameter_prefix}"

  name           = "${local.conf.name_prefix}-EC2-${local.conf.node_key}-${local.node.node_id}"
  eip_name       = "${local.conf.name_prefix}-EIP-${local.conf.node_key}-${local.node.node_id}"
  ec2_arn_prefix = "arn:aws:ec2:${local.node_region}:${local.env.aws_account_id}"

  ec2_asg = {
    (local.conf.node_key) = {
      # IAM 이름에도 쓴다 (글로벌이라 숏코드 필요)
      name              = local.name
      number            = local.conf.node_number
      root_volume_name  = "${local.conf.name_prefix}-EBS-${local.conf.node_key}-${local.node.node_id}-ROOT"
      ami_ssm_parameter = local.node.ami_ssm_parameter
      instance_type     = local.node.instance_type
      iam = {
        managed_policy_arns = concat(
          ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"],
          local.cw.enabled ? ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"] : [],
        )
        inline_policies = {
          WIREGUARD-KEYS = jsonencode({
            Version = "2012-10-17"
            Statement = [
              { Effect = "Allow", Action = ["ssm:GetParameter"], Resource = "${local.param_arn}/SERVER/PRIVATE-KEY" },
              { Effect = "Allow", Action = ["ssm:GetParametersByPath"], Resource = ["${local.param_arn}/PEERS/${local.node_region}", "${local.param_arn}/PEERS/${local.node_region}/*"] },
              { Effect = "Allow", Action = ["ec2:DescribeAddresses"], Resource = "*" },
              { Effect = "Allow", Action = ["ec2:AssociateAddress"], Resource = "${local.ec2_arn_prefix}:elastic-ip/*" },
              { Effect = "Allow", Action = ["ec2:AssociateAddress"], Resource = "${local.ec2_arn_prefix}:instance/*", Condition = { StringEquals = { "ec2:ResourceTag/Name" = local.name } } },
            ]
          })
        }
      }

      # userdata 한도 16KB. 바꾸면 인스턴스 교체
      user_data = templatefile("${local.tpl}/userdata.sh.tftpl", {
        NODE_REGION       = local.node_region
        EIP_NAME          = local.eip_name
        PARAM_REGION      = local.env.aws_main_region
        WG_PARAM_PATH     = local.conf.wireguard_parameter_prefix
        WG_PORT           = local.conf.wireguard.port
        WG_TUNNEL_CIDR    = local.node.tunnel_cidr
        WG_SERVER_ADDRESS = "${cidrhost(local.node.tunnel_cidr, 1)}/${split("/", local.node.tunnel_cidr)[1]}"
        NODE_FILES = merge(
          { for dst, f in local.node_files : dst => chomp(file("${local.tpl}/${f}")) },
          local.cw.enabled ? { "/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json" = local.cwagent_config } : {},
        )
        CWAGENT_ENABLED = local.cw.enabled
      })

      wireguard = {
        port        = local.conf.wireguard.port
        tunnel_cidr = local.node.tunnel_cidr
        # <host> = PEERS 파라미터의 host
        client_address              = "${trimsuffix(cidrhost(local.node.tunnel_cidr, 0), "0")}<host>/32"
        client_dns                  = local.node.client_dns
        server_public_key_parameter = "${local.conf.wireguard_parameter_prefix}/SERVER/PUBLIC-KEY"
        client_allowed_ips          = local.conf.client_allowed_ips
      }
    }
  }
}
