mock_provider "aws" {
  mock_data "aws_default_tags" {
    defaults = { tags = { Project = "T" } }
  }
}

variables {
  role_name              = "T-ROLE"
  instance_profile_name  = "T-PROFILE"
  launch_template_name   = "T-LT"
  asg_name               = "T-ASG"
  image_id               = "resolve:ssm:/aws/service/ami"
  instance_type          = "t4g.nano"
  subnet_ids             = ["subnet-a", "subnet-b"]
  security_group_ids     = ["sg-1"]
  user_data              = "#!/bin/bash"
  managed_policy_arns    = ["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"]
  inline_policies        = { KEYS = "{}" }
  instance_tags          = { Name = "T-EC2" }
  network_interface_tags = { Name = "T-ENI" }

  asg_min_size         = 1
  asg_max_size         = 1
  asg_desired_capacity = 1
}

run "asg" {
  command = plan

  assert {
    condition     = aws_autoscaling_group.this[0].max_size == 1 && toset(aws_autoscaling_group.this[0].vpc_zone_identifier) == toset(["subnet-a", "subnet-b"])
    error_message = "1대, 서브넷 전부"
  }

  assert {
    condition     = aws_launch_template.this[0].tag_specifications[0].tags["Name"] == "T-EC2" && aws_launch_template.this[0].tag_specifications[0].tags["Project"] == "T" && aws_launch_template.this[0].tag_specifications[2].tags["Name"] == "T-ENI"
    error_message = "인스턴스 / ENI 태그 + default_tags"
  }

  assert {
    condition     = aws_launch_template.this[0].user_data == base64encode("#!/bin/bash") && aws_launch_template.this[0].block_device_mappings[0].device_name == "/dev/sda1"
    error_message = "userdata 는 base64 로, 기본값은 지금 값"
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.this) == 0 && length(aws_iam_role_policy_attachment.this) == 1 && aws_iam_role_policy.this["KEYS"].name == "KEYS"
    error_message = "로그 그룹은 이름을 줄 때만, 정책은 준 그대로"
  }
}

run "subnet_default_public_ip" {
  command = plan

  assert {
    condition     = length(aws_launch_template.this[0].network_interfaces) == 0 && toset(aws_launch_template.this[0].vpc_security_group_ids) == toset(["sg-1"])
    error_message = "공인 IP 를 안 정하면 서브넷 기본값을 따르고 SG 는 템플릿에 바로 붙는다"
  }
}

run "public_ip" {
  command = plan

  variables {
    associate_public_ip_address = true
  }

  assert {
    condition     = tobool(aws_launch_template.this[0].network_interfaces[0].associate_public_ip_address) && toset(aws_launch_template.this[0].network_interfaces[0].security_groups) == toset(["sg-1"])
    error_message = "공인 IP 와 SG 를 네트워크 인터페이스에 적는다"
  }
}

run "log_group" {
  command = plan

  variables {
    log_group_name = "/T/EGRESS"
  }

  assert {
    condition     = aws_cloudwatch_log_group.this[0].name == "/T/EGRESS" && aws_cloudwatch_log_group.this[0].retention_in_days == 1
    error_message = "로그 그룹, 보관 기본 1일"
  }
}

run "asg_default_zero" {
  command = plan

  variables {
    asg_min_size         = null
    asg_max_size         = null
    asg_desired_capacity = null
  }

  assert {
    condition     = aws_autoscaling_group.this[0].desired_capacity == 0 && aws_autoscaling_group.this[0].max_size == 0
    error_message = "대수를 비우면 0"
  }
}

run "asg_desired_over_max" {
  command = plan

  variables {
    asg_desired_capacity = 2
  }

  expect_failures = [var.asg_desired_capacity]
}

run "refresh_both_100" {
  command = plan

  variables {
    refresh_min_healthy_percentage = 100
    refresh_max_healthy_percentage = 100
  }

  expect_failures = [var.refresh_max_healthy_percentage]
}

run "user_data_too_big" {
  command = plan

  variables {
    user_data = format("%16385s", "")
  }

  expect_failures = [var.user_data]
}

run "disabled" {
  command = plan

  variables {
    enabled    = false
    subnet_ids = []
  }

  assert {
    condition     = length(aws_autoscaling_group.this) == 0 && length(aws_iam_role.this) == 0 && length(aws_iam_role_policy.this) == 0
    error_message = "꺼지면 아무것도 없다"
  }
}

run "no_subnet" {
  command = plan

  variables {
    subnet_ids = []
  }

  expect_failures = [var.subnet_ids]
}
