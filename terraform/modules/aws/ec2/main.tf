# ---------------------------------------------------------
# EC2 인스턴스 + IAM 역할
#   - 역할을 기본으로 같이 만든다: <인스턴스 이름>-role (정책은 iam.managed_policy_arns / iam.inline_policies)
#   - 외부 역할을 쓰려면 iam.role_arn 을 준다 (이때는 역할을 만들지 않고 정책도 붙이지 않는다)
#   - 어느 쪽이든 instance profile(<인스턴스 이름>-profile) 을 만들어 인스턴스에 붙인다
#   ※ IAM 은 글로벌이라 인스턴스 이름이 계정 안에서 (리전이 달라도) 겹치지 않아야 한다
# ---------------------------------------------------------
locals {
  # 역할을 새로 만들 인스턴스
  create_roles = { for k, v in var.instances : k => v if v.iam.role_arn == null }

  # 인스턴스 → 쓸 역할 이름 (만든 역할 또는 외부 역할 ARN 의 마지막 부분)
  role_names = { for k, v in var.instances : k =>
    v.iam.role_arn == null ? aws_iam_role.this[k].name : element(split("/", v.iam.role_arn), length(split("/", v.iam.role_arn)) - 1)
  }

  # 만든 역할에 붙일 관리형 정책 / 인라인 정책 (key = 인스턴스key/정책)
  policy_attachments = { for a in flatten([
    for k, v in local.create_roles : [for arn in v.iam.managed_policy_arns : { key = "${k}/${arn}", instance = k, policy_arn = arn }]
  ]) : a.key => a }
  inline_policies = { for p in flatten([
    for k, v in local.create_roles : [for name, policy in v.iam.inline_policies : { key = "${k}/${name}", instance = k, name = name, policy = policy }]
  ]) : p.key => p }
}

resource "aws_iam_role" "this" {
  for_each = local.create_roles

  name        = "${each.value.name}-role"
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

  role       = aws_iam_role.this[each.value.instance].name
  policy_arn = each.value.policy_arn
}

resource "aws_iam_role_policy" "this" {
  for_each = local.inline_policies

  name   = each.value.name
  role   = aws_iam_role.this[each.value.instance].id
  policy = each.value.policy
}

resource "aws_iam_instance_profile" "this" {
  for_each = var.instances

  name = "${each.value.name}-profile"
  role = local.role_names[each.key]

  tags = merge(var.tags, each.value.tags)
}

# ami_id 를 주지 않으면 SSM 퍼블릭 파라미터에서 AMI 를 찾는다
data "aws_ssm_parameter" "ami" {
  for_each = { for k, v in var.instances : k => v if v.ami_id == null }

  name = each.value.ami_ssm_parameter
}

# provider default_tags 는 volume_tags 에 적용되지 않아 직접 합친다
data "aws_default_tags" "this" {}

resource "aws_instance" "this" {
  for_each = var.instances

  ami                    = each.value.ami_id != null ? each.value.ami_id : data.aws_ssm_parameter.ami[each.key].value
  instance_type          = each.value.instance_type
  subnet_id              = each.value.subnet_id
  vpc_security_group_ids = each.value.security_group_ids
  key_name               = each.value.key_name
  iam_instance_profile   = aws_iam_instance_profile.this[each.key].name
  source_dest_check      = each.value.source_dest_check

  # 보호: 콘솔 / API 로 중지(stop), 종료(terminate) 하지 못하게 한다
  #   종료 보호를 켜면 Terraform destroy / 교체도 막힌다 (먼저 false 로 apply 해야 지울 수 있다)
  disable_api_stop        = each.value.stop_protection
  disable_api_termination = each.value.termination_protection

  user_data                   = each.value.user_data
  user_data_replace_on_change = each.value.user_data_replace_on_change

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2
  }

  root_block_device {
    volume_type = each.value.root_volume_type
    volume_size = each.value.root_volume_size
    encrypted   = true
  }

  tags        = merge(var.tags, each.value.tags, { Name = each.value.name })
  volume_tags = merge(data.aws_default_tags.this.tags, var.tags, each.value.tags, { Name = "${each.value.name}-root" })

  lifecycle {
    # SSM 파라미터의 AMI 최신화로 인한 재생성 방지 (교체하려면 replace 또는 ami_id 지정)
    ignore_changes = [ami]
  }
}
