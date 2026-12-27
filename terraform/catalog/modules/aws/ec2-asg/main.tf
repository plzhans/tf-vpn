locals {
  count = var.enabled ? 1 : 0
}

# provider default_tags 는 tag_specifications 에 적용되지 않아 직접 합친다
data "aws_default_tags" "this" {}

resource "aws_cloudwatch_log_group" "this" {
  count = var.enabled && var.log_group_name != null ? 1 : 0

  name              = var.log_group_name
  retention_in_days = var.log_group_retention_days
  kms_key_id        = var.log_group_kms_key_arn

  tags = var.tags
}

resource "aws_iam_role" "this" {
  count = local.count

  name        = var.role_name
  description = var.role_description

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = var.enabled ? toset(var.managed_policy_arns) : toset([])

  role       = aws_iam_role.this[0].name
  policy_arn = each.key
}

resource "aws_iam_role_policy" "this" {
  for_each = var.enabled ? var.inline_policies : {}

  name   = each.key
  role   = aws_iam_role.this[0].id
  policy = each.value
}

resource "aws_iam_instance_profile" "this" {
  count = local.count

  name = var.instance_profile_name
  role = aws_iam_role.this[0].name

  tags = var.tags
}

resource "aws_launch_template" "this" {
  count = local.count

  name                   = var.launch_template_name
  image_id               = var.image_id
  instance_type          = var.instance_type
  vpc_security_group_ids = var.associate_public_ip_address == null ? var.security_group_ids : null
  user_data              = var.user_data == null ? null : base64encode(var.user_data)
  update_default_version = var.update_default_version

  iam_instance_profile {
    name = aws_iam_instance_profile.this[0].name
  }

  dynamic "network_interfaces" {
    for_each = var.associate_public_ip_address == null ? [] : [1]
    content {
      associate_public_ip_address = var.associate_public_ip_address
      security_groups             = var.security_group_ids
      delete_on_termination       = true
    }
  }

  metadata_options {
    http_endpoint          = var.metadata_http_endpoint
    http_tokens            = var.metadata_http_tokens
    instance_metadata_tags = var.metadata_instance_tags
  }

  block_device_mappings {
    device_name = var.root_device_name

    ebs {
      volume_type           = var.root_volume_type
      volume_size           = var.root_volume_size
      encrypted             = var.root_volume_encrypted
      delete_on_termination = var.root_volume_delete_on_termination
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(data.aws_default_tags.this.tags, var.tags, var.instance_tags)
  }

  tag_specifications {
    resource_type = "volume"
    tags          = merge(data.aws_default_tags.this.tags, var.tags, var.volume_tags)
  }

  tag_specifications {
    resource_type = "network-interface"
    tags          = merge(data.aws_default_tags.this.tags, var.tags, var.network_interface_tags)
  }

  tags = merge(var.tags, { Name = var.launch_template_name })
}

resource "aws_autoscaling_group" "this" {
  count = local.count

  name                = var.asg_name
  min_size            = var.asg_min_size
  max_size            = var.asg_max_size
  desired_capacity    = var.asg_desired_capacity
  vpc_zone_identifier = var.subnet_ids
  health_check_type   = var.health_check_type

  wait_for_capacity_timeout = var.wait_for_capacity_timeout

  launch_template {
    id      = aws_launch_template.this[0].id
    version = aws_launch_template.this[0].latest_version
  }

  instance_refresh {
    strategy = var.refresh_strategy
    preferences {
      min_healthy_percentage = var.refresh_min_healthy_percentage
      max_healthy_percentage = var.refresh_max_healthy_percentage
      instance_warmup        = var.refresh_instance_warmup
    }
  }

  dynamic "tag" {
    for_each = merge(data.aws_default_tags.this.tags, var.tags, { Name = var.asg_name })
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = false
    }
  }
}
