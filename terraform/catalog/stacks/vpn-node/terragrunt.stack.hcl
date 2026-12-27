locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  env_dir = dirname(find_in_parent_folders("env.hcl"))

  units  = find_in_parent_folders("catalog/units")
  node   = local.env.vpn.node
  region = values.region

  # env.hcl vpn.regions 에 있으면 네트워크, egress.enabled = true 면 노드까지
  # 빠지면 apply 가 지운다
  region_enabled = contains(keys(local.env.vpn.regions), local.region)
  egress         = try(local.env.vpn.regions[local.region].egress, {})
  egress_enabled = local.region_enabled && try(local.egress.enabled, false) == true

  code        = upper(values.short_code)
  node_key    = "EGRESS"
  name_prefix = local.env.name_prefix
  # 그룹은 Terraform 이 만든다
  # (agent 가 만들면 보관 기한 없이 destroy 후에도 남는다)
  log_group_name = "/${local.name_prefix}/${local.node_key}"

  asg_min_size         = try(local.egress.min, 1)
  asg_max_size         = try(local.egress.max, 1)
  asg_desired_capacity = try(local.egress.desired, local.asg_min_size)

  vpn         = local.env.vpn
  vpc_cidr    = local.env.vpn_networks[local.region].vpc_cidr
  tunnel_cidr = local.env.vpn_networks[local.region].tunnel_cidr
  # 노드는 터널 첫 주소
  tunnel_server_address = "${cidrhost(local.tunnel_cidr, 1)}/24"

  # hvpn-admin 이 만드는 경로
  #   HOSTS/<리전>/<host>
  #   CLIENTS/<user>/<device>/PRIVATE-KEY
  #   PEERS/<리전>/<user>/<device> (노드가 읽음)
  # 노드가 쓰는 경로: ENDPOINTS/<리전>/<인스턴스 ID> = 공인 IP (WireGuard 가 떠 있을 때만)
  parameter_path = "/${local.name_prefix}/CP/WIREGUARD"
  endpoint_path  = "${local.parameter_path}/ENDPOINTS/${local.region}"
  port           = local.vpn.tunnel_port
}

unit "azs" {
  source = "${local.units}/aws/vpn-node/availability-zones"
  path   = "availability-zones"

  values = {
    enabled         = local.region_enabled
    provider_region = local.region
    instance_type   = try(local.egress.instance_type, local.node.instance_type)
  }

  # opt-in 리전은 메인 리전 account-region 유닛이 먼저 켠다
  autoinclude {
    dependencies {
      paths = ["${local.env_dir}/account-region"]
    }
  }
}

# 리전 로그 그룹 (Lambda, 노드, Flow Logs) 이 같이 쓰는 키
unit "kms" {
  source = "${local.units}/aws/vpn-node/kms"
  path   = "kms"

  values = {
    enabled         = local.region_enabled && local.env.logs_cmk_enabled
    provider_region = local.region
    name_prefix     = local.name_prefix
    name_suffix     = "${local.node_key}-${local.code}"
  }

  autoinclude {
    dependencies {
      paths = ["${local.env_dir}/account-region"]
    }
  }
}

unit "network" {
  source = "${local.units}/aws/vpn-node/vpc"
  path   = "network"

  values = {
    enabled         = local.region_enabled
    provider_region = local.region
    name_prefix     = local.name_prefix
    name_suffix     = "${local.node_key}-${local.code}"
    cidr            = local.vpc_cidr

    flow_log_enabled        = local.env.vpc_flow_logs_enabled
    flow_log_group_name     = "/${local.name_prefix}/VPC-${local.node_key}"
    flow_log_retention_days = try(local.env.vpc_flow_logs.retention_days, 0)
    flow_log_traffic_type   = try(local.env.vpc_flow_logs.traffic_type, "ALL")
  }

  autoinclude {
    dependency "azs" {
      config_path  = unit.azs.path
      skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

      mock_outputs                            = { names = ["us-east-1a"] }
      mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
    }

    dependency "kms" {
      config_path  = unit.kms.path
      skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

      mock_outputs                            = { key_arns = {} }
      mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
    }
  }
}

unit "security_group" {
  source = "${local.units}/aws/vpn-node/security-group"
  path   = "security-group"

  values = {
    enabled         = local.region_enabled
    provider_region = local.region
    name_prefix     = local.name_prefix
    name_suffix     = "${local.node_key}-${local.code}"
    wireguard_port  = local.port
  }

  autoinclude {
    dependency "network" {
      config_path  = unit.network.path
      skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

      mock_outputs                            = { vpc_id = "vpc-00000000000000000" }
      mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
    }

    inputs = {
      vpc_id = dependency.network.outputs.vpc_id
    }
  }
}

# 꺼지는 노드의 ENDPOINTS 등록을 지운다 (노드는 꺼질 때 스스로 못 지운다)
unit "node_deregister" {
  source = "${local.units}/aws/vpn-node/lambda"
  path   = "node-deregister"

  values = {
    enabled            = local.egress_enabled
    skip               = local.node.skip
    provider_region    = local.region
    name_prefix        = local.name_prefix
    name_suffix        = "NODE-DEREGISTER-${local.code}"
    log_group_name     = "/${local.name_prefix}/LMD-NODE-DEREGISTER"
    log_retention_days = try(local.env.lambda.logs_retention_days, 1)
    parameter_region   = local.env.aws_main_region
    endpoint_path      = local.endpoint_path
  }

  autoinclude {
    dependency "kms" {
      config_path  = unit.kms.path
      skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

      mock_outputs                            = { key_arns = {} }
      mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
    }

    inputs = {
      log_kms_key_arn = lookup(dependency.kms.outputs.key_arns, "LOGS", null)
    }
  }
}

unit "node_deregister_rule" {
  source = "${local.units}/aws/vpn-node/eventbridge-rule"
  path   = "node-deregister-rule"

  values = {
    enabled         = local.egress_enabled
    skip            = local.node.skip
    provider_region = local.region
    name_prefix     = local.name_prefix
    name_suffix     = "NODE-DEREGISTER-${local.code}"
    # stopped 노드도 공인 IP 를 잃는다
    instance_states = ["shutting-down", "stopping"]
  }

  autoinclude {
    dependency "node_deregister" {
      config_path  = unit.node_deregister.path
      skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

      mock_outputs                            = { function_arn = "arn:aws:lambda:us-east-1:000000000000:function:mock" }
      mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
    }

    inputs = {
      targets = {
        node-deregister = { arn = dependency.node_deregister.outputs.function_arn, lambda_permission = true }
      }
    }
  }
}

unit "node" {
  source = "${local.units}/aws/vpn-node/ec2-asg"
  path   = "node"

  values = {
    enabled                        = local.egress_enabled
    skip                           = local.node.skip
    name_prefix                    = local.name_prefix
    name_suffix                    = "${local.node_key}-${local.code}"
    asg_min_size                   = local.asg_min_size
    asg_max_size                   = local.asg_max_size
    asg_desired_capacity           = local.asg_desired_capacity
    log_group_name                 = local.log_group_name
    provider_region                = local.region
    parameter_region               = local.env.aws_main_region
    parameter_path                 = local.parameter_path
    ami_ssm_parameter              = try(local.egress.ami_ssm_parameter, local.node.ami_ssm_parameter)
    instance_type                  = try(local.egress.instance_type, local.node.instance_type)
    wireguard_port                 = local.port
    tunnel_cidr                    = local.tunnel_cidr
    tunnel_server_address          = local.tunnel_server_address
    cloudwatch_enabled             = local.node.cloudwatch_enabled
    cloudwatch_retention_days      = try(local.node.cloudwatch_logs_retention_days, 1)
    refresh_min_healthy_percentage = local.node.refresh_min_healthy_percentage
    refresh_max_healthy_percentage = local.node.refresh_max_healthy_percentage
    refresh_instance_warmup        = local.node.refresh_instance_warmup
  }

  autoinclude {
    # 함수가 노드보다 먼저 생기고 나중에 지워져야 꺼지는 노드 등록이 남지 않는다
    dependency "node_deregister_rule" {
      config_path  = unit.node_deregister_rule.path
      skip_outputs = true
    }

    dependency "kms" {
      config_path  = unit.kms.path
      skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

      mock_outputs                            = { key_arns = {} }
      mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
    }

    dependency "network" {
      config_path  = unit.network.path
      skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

      mock_outputs                            = { public_subnet_ids = { a = "subnet-00000000000000000" } }
      mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
    }

    dependency "security_group" {
      config_path  = unit.security_group.path
      skip_outputs = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"

      mock_outputs                            = { security_group_id = "sg-00000000000000000" }
      mock_outputs_allowed_terraform_commands = ["validate", "plan", "init", "providers", "destroy", "render"]
    }

    inputs = {
      subnet_ids            = values(dependency.network.outputs.public_subnet_ids)
      security_group_ids    = [dependency.security_group.outputs.security_group_id]
      log_group_kms_key_arn = lookup(dependency.kms.outputs.key_arns, "LOGS", null)
    }
  }
}
