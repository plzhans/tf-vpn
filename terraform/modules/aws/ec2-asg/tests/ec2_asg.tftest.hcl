mock_provider "aws" {
  mock_data "aws_default_tags" {
    defaults = { tags = { Project = "T" } }
  }
}

variables {
  groups = {
    node = {
      name              = "T-EC2"
      ami_ssm_parameter = "/aws/service/ami"
      instance_type     = "t4g.nano"
      subnet_ids        = ["subnet-a", "subnet-b"]
    }
  }
}

run "ssm_ami" {
  command = plan

  assert {
    condition     = aws_launch_template.this["node"].image_id == "resolve:ssm:/aws/service/ami"
    error_message = "AMI 는 띄울 때 SSM 에서 읽는다"
  }

  assert {
    condition     = aws_autoscaling_group.this["node"].max_size == 1 && toset(aws_autoscaling_group.this["node"].vpc_zone_identifier) == toset(["subnet-a", "subnet-b"])
    error_message = "1대, 서브넷 전부"
  }

  assert {
    condition     = aws_launch_template.this["node"].tag_specifications[0].tags["Name"] == "T-EC2" && aws_launch_template.this["node"].tag_specifications[0].tags["Project"] == "T"
    error_message = "인스턴스 Name + default_tags"
  }
}

run "ami_id" {
  command = plan

  variables {
    groups = { node = { name = "T-EC2", ami_id = "ami-1", instance_type = "t4g.nano", subnet_ids = ["subnet-a"] } }
  }

  assert {
    condition     = aws_launch_template.this["node"].image_id == "ami-1"
    error_message = "ami_id 그대로"
  }
}

run "no_ami" {
  command = plan

  variables {
    groups = { node = { name = "T-EC2", instance_type = "t4g.nano", subnet_ids = ["subnet-a"] } }
  }

  expect_failures = [var.groups]
}

run "no_subnet" {
  command = plan

  variables {
    groups = { node = { name = "T-EC2", ami_id = "ami-1", instance_type = "t4g.nano", subnet_ids = [] } }
  }

  expect_failures = [var.groups]
}

run "external_role_with_policy" {
  command = plan

  variables {
    groups = { node = { name = "T-EC2", ami_id = "ami-1", instance_type = "t4g.nano", subnet_ids = ["subnet-a"], iam = { role_arn = "arn:aws:iam::1:role/R", managed_policy_arns = ["arn:x"] } } }
  }

  expect_failures = [var.groups]
}
