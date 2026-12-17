# ami_id 를 주지 않으면 SSM 퍼블릭 파라미터에서 AMI 를 찾는다
data "aws_ssm_parameter" "ami" {
  count = var.ami_id == null ? 1 : 0

  name = var.ami_ssm_parameter
}

# provider default_tags 는 volume_tags 에 적용되지 않아 직접 합친다
data "aws_default_tags" "this" {}

resource "aws_instance" "this" {
  ami                    = var.ami_id != null ? var.ami_id : data.aws_ssm_parameter.ami[0].value
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = var.security_group_ids
  key_name               = var.key_name
  iam_instance_profile   = var.iam_instance_profile
  source_dest_check      = var.source_dest_check

  user_data                   = var.user_data
  user_data_replace_on_change = var.user_data_replace_on_change

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2
  }

  root_block_device {
    volume_type = var.root_volume_type
    volume_size = var.root_volume_size
    encrypted   = true
  }

  tags        = merge(var.tags, { Name = var.name })
  volume_tags = merge(data.aws_default_tags.this.tags, var.tags, { Name = "${var.name}-root" })

  lifecycle {
    # SSM 파라미터의 AMI 최신화로 인한 재생성 방지 (교체하려면 replace 또는 ami_id 지정)
    ignore_changes = [ami]

    precondition {
      condition     = var.ami_id != null || var.ami_ssm_parameter != null
      error_message = "ami_id 또는 ami_ssm_parameter 중 하나는 지정해야 합니다."
    }
  }
}
