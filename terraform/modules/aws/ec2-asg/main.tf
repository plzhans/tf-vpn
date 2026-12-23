locals {
  create_roles = { for k, v in var.groups : k => v if v.iam.role_arn == null }

  role_names = { for k, v in var.groups : k =>
    v.iam.role_arn == null ? aws_iam_role.this[k].name : element(split("/", v.iam.role_arn), length(split("/", v.iam.role_arn)) - 1)
  }

  policy_attachments = { for a in flatten([
    for k, v in local.create_roles : [for arn in v.iam.managed_policy_arns : { key = "${k}/${arn}", group = k, policy_arn = arn }]
  ]) : a.key => a }
  inline_policies = { for p in flatten([
    for k, v in local.create_roles : [for name, policy in v.iam.inline_policies : { key = "${k}/${name}", group = k, name = name, policy = policy }]
  ]) : p.key => p }
}

resource "aws_iam_role" "this" {
  for_each = local.create_roles

  name        = "${each.value.name}-ROLE"
  description = "EC2 ${each.value.name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = merge(var.tags, each.value.tags)
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = local.policy_attachments

  role       = aws_iam_role.this[each.value.group].name
  policy_arn = each.value.policy_arn
}

resource "aws_iam_role_policy" "this" {
  for_each = local.inline_policies

  name   = each.value.name
  role   = aws_iam_role.this[each.value.group].id
  policy = each.value.policy
}

resource "aws_iam_instance_profile" "this" {
  for_each = var.groups

  name = "${each.value.name}-PROFILE"
  role = local.role_names[each.key]

  tags = merge(var.tags, each.value.tags)
}

# provider default_tags 는 tag_specifications 에 적용되지 않아 직접 합친다
data "aws_default_tags" "this" {}

resource "aws_launch_template" "this" {
  for_each = var.groups

  name                   = "${each.value.name}-LT"
  image_id               = each.value.ami_id != null ? each.value.ami_id : "resolve:ssm:${each.value.ami_ssm_parameter}"
  instance_type          = each.value.instance_type
  vpc_security_group_ids = each.value.security_group_ids
  user_data              = each.value.user_data == null ? null : base64encode(each.value.user_data)
  update_default_version = true

  iam_instance_profile {
    name = aws_iam_instance_profile.this[each.key].name
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  block_device_mappings {
    device_name = each.value.root_device_name

    ebs {
      volume_type           = each.value.root_volume_type
      volume_size           = each.value.root_volume_size
      encrypted             = true
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(data.aws_default_tags.this.tags, var.tags, each.value.tags, { Name = each.value.name })
  }

  tag_specifications {
    resource_type = "volume"
    tags          = merge(data.aws_default_tags.this.tags, var.tags, each.value.tags, { Name = coalesce(each.value.root_volume_name, "${each.value.name}-VOL-ROOT") })
  }

  tags = merge(var.tags, each.value.tags, { Name = "${each.value.name}-LT" })
}

resource "aws_autoscaling_group" "this" {
  for_each = var.groups

  name                = "${each.value.name}-ASG"
  min_size            = 1
  max_size            = 1
  desired_capacity    = 1
  vpc_zone_identifier = each.value.subnet_ids
  health_check_type   = "EC2"

  wait_for_capacity_timeout = each.value.wait_for_capacity_timeout

  launch_template {
    id      = aws_launch_template.this[each.key].id
    version = aws_launch_template.this[each.key].latest_version
  }

  # 한 대라 새 버전은 끄고 다시 띄운다
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 0
    }
  }

  dynamic "tag" {
    for_each = merge(data.aws_default_tags.this.tags, var.tags, each.value.tags, { Name = "${each.value.name}-ASG" })
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = false
    }
  }
}
