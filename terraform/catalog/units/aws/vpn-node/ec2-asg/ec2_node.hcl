locals {
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals

  # IAM 이름에도 쓴다 (글로벌이라 숏코드 필요)
  name      = "${values.name_prefix}-EC2-${values.name_suffix}"
  asg_name  = "${local.name}-ASG"
  region    = values.provider_region
  param_arn = "arn:aws:ssm:${values.parameter_region}:${local.account.aws_account_id}:parameter${values.parameter_path}"
  ec2_arn   = "arn:aws:ec2:${local.region}:${local.account.aws_account_id}"

  # 값이 엇갈려 들어와도 min <= desired <= max 가 되게
  asg_min_size         = min(values.asg_min_size, values.asg_max_size, values.asg_desired_capacity)
  asg_max_size         = max(values.asg_min_size, values.asg_max_size, values.asg_desired_capacity)
  asg_desired_capacity = max(local.asg_min_size, min(values.asg_desired_capacity, local.asg_max_size))

  node_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["ssm:GetParameter"], Resource = "${local.param_arn}/SERVER/PRIVATE-KEY" },
      { Effect = "Allow", Action = ["ssm:GetParametersByPath"], Resource = ["${local.param_arn}/PEERS/${local.region}", "${local.param_arn}/PEERS/${local.region}/*"] },
      # wg-quick@wg0 이 뜨면 자기 공인 IP 를 등록, 멈추면 삭제 (userdata/files/wg-endpoint.sh)
      { Effect = "Allow", Action = ["ssm:PutParameter", "ssm:DeleteParameter"], Resource = "${local.param_arn}/ENDPOINTS/${local.region}/*" },
      # userdata 가 인스턴스 / 루트 볼륨 / ENI 의 Name 에 인스턴스 ID 를 붙인다. 이 노드 그룹 것의 Name 만 바꿀 수 있다
      { Effect = "Allow", Action = ["ec2:DescribeVolumes"], Resource = "*" },
      {
        Effect    = "Allow"
        Action    = ["ec2:CreateTags"]
        Resource  = "${local.ec2_arn}:instance/*"
        Condition = { StringEquals = { "ec2:ResourceTag/aws:autoscaling:groupName" = local.asg_name }, "ForAllValues:StringEquals" = { "aws:TagKeys" = ["Name"] } }
      },
      {
        Effect    = "Allow"
        Action    = ["ec2:CreateTags"]
        Resource  = "${local.ec2_arn}:volume/*"
        Condition = { StringLike = { "ec2:ResourceTag/Name" = "${values.name_prefix}-EBS-${values.name_suffix}-*" }, "ForAllValues:StringEquals" = { "aws:TagKeys" = ["Name"] } }
      },
      {
        Effect    = "Allow"
        Action    = ["ec2:CreateTags"]
        Resource  = "${local.ec2_arn}:network-interface/*"
        Condition = { StringLike = { "ec2:ResourceTag/Name" = "${values.name_prefix}-ENI-${values.name_suffix}*" }, "ForAllValues:StringEquals" = { "aws:TagKeys" = ["Name"] } }
      },
    ]
  })

  userdata_dir = "${get_terragrunt_dir()}/userdata"
  node_files = {
    "/usr/local/sbin/wg-sync"                                  = "wg-sync.sh"
    "/usr/local/lib/wg-node/wg-peers.py"                       = "wg-peers.py"
    "/usr/local/lib/wg-node/wg0.interface"                     = "wg0.interface"
    "/etc/systemd/system/wg-sync.service"                      = "wg-sync.service"
    "/etc/systemd/system/wg-sync.timer"                        = "wg-sync.timer"
    "/usr/local/sbin/wg-endpoint"                              = "wg-endpoint.sh"
    "/etc/systemd/system/wg-quick@wg0.service.d/endpoint.conf" = "wg-quick-endpoint.conf"
  }

  ec2 = {
    role_name             = "${local.name}-ROLE"
    role_description      = "EC2 ${local.name}"
    instance_profile_name = "${local.name}-PROFILE"
    launch_template_name  = "${local.name}-LT"
    asg_name              = local.asg_name
    managed_policy_arns = concat(
      ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"],
      values.cloudwatch_enabled ? ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"] : [],
    )
    inline_policies = { WIREGUARD-KEYS = local.node_policy }

    # 그룹은 Terraform 이 만든다 (agent 가 만들면 보관 기한 없이 destroy 후에도 남는다)
    log_group_name           = values.cloudwatch_enabled ? values.log_group_name : null
    log_group_retention_days = values.cloudwatch_retention_days

    # AMI 는 띄울 때 SSM 에서 읽는다 (plan 에 AMI 변경이 안 생긴다)
    image_id      = "resolve:ssm:${values.ami_ssm_parameter}"
    instance_type = values.instance_type

    # 노드 Endpoint = 인스턴스 공인 IP. 서브넷 자동 할당은 끈다 (다른 서버가 노출되지 않게)
    associate_public_ip_address = true

    # userdata 가 처음 Name 을 IMDS 로 읽어 <Name>-<인스턴스 ID 끝 8자리> 로 바꾼다 (볼륨 / ENI 도 같은 끝 8자리)
    # Run Command 대상은 ASG 가 붙이는 aws:autoscaling:groupName
    metadata_instance_tags = "enabled"
    instance_tags          = { Name = local.name }
    volume_tags            = { Name = "${values.name_prefix}-EBS-${values.name_suffix}-ROOT" }
    network_interface_tags = { Name = "${values.name_prefix}-ENI-${values.name_suffix}" }

    asg_min_size                   = local.asg_min_size
    asg_max_size                   = local.asg_max_size
    asg_desired_capacity           = local.asg_desired_capacity
    refresh_min_healthy_percentage = values.refresh_min_healthy_percentage
    refresh_max_healthy_percentage = values.refresh_max_healthy_percentage
    refresh_instance_warmup        = values.refresh_instance_warmup

    # 키는 넣지 않는다 (userdata 는 시작 템플릿 / 로그에 남는다)
    user_data = templatefile("${local.userdata_dir}/userdata.sh.tftpl", {
      NODE_REGION       = values.provider_region
      PARAM_REGION      = values.parameter_region
      WG_PARAM_PATH     = values.parameter_path
      WG_PORT           = values.wireguard_port
      WG_TUNNEL_CIDR    = values.tunnel_cidr
      WG_SERVER_ADDRESS = values.tunnel_server_address
      NODE_FILES = merge(
        { for dst, f in local.node_files : dst => chomp(file("${local.userdata_dir}/files/${f}")) },
        values.cloudwatch_enabled ? {
          "/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json" = chomp(templatefile("${local.userdata_dir}/cloudwatch-agent.json.tftpl", { LOG_GROUP_NAME = values.log_group_name }))
        } : {},
      )
      CWAGENT_ENABLED = values.cloudwatch_enabled
    })
  }
}
