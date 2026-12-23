mock_provider "aws" {}

run "service_name" {
  command = plan

  variables {
    roles = {
      autoscaling = { aws_service_name = "autoscaling.amazonaws.com" }
    }
  }

  assert {
    condition     = aws_iam_service_linked_role.this["autoscaling"].aws_service_name == "autoscaling.amazonaws.com"
    error_message = "서비스 이름 그대로"
  }
}

run "bad_service_name" {
  command = plan

  variables {
    roles = {
      autoscaling = { aws_service_name = "autoscaling" }
    }
  }

  expect_failures = [var.roles]
}
