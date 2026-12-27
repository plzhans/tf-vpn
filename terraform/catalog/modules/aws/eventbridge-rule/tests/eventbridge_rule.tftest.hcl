mock_provider "aws" {
  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:ap-south-1:111111111111:rule/T-RULE" }
  }
}

variables {
  name          = "T-RULE"
  event_pattern = { source = ["aws.ec2"] }
  targets = {
    fn = { arn = "arn:aws:lambda:ap-south-1:111111111111:function:T-LMD", lambda_permission = true }
    q  = { arn = "arn:aws:sqs:ap-south-1:111111111111:T-Q", retry_policy = {} }
  }
}

run "rule" {
  command = apply

  assert {
    condition     = aws_cloudwatch_event_rule.this[0].event_bus_name == "default" && jsondecode(aws_cloudwatch_event_rule.this[0].event_pattern).source[0] == "aws.ec2"
    error_message = "기본 버스, 패턴 JSON"
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["q"].retry_policy[0].maximum_retry_attempts == 3 && length(aws_cloudwatch_event_target.this["fn"].retry_policy) == 0
    error_message = "재시도 기본값은 준 대상에만"
  }

  assert {
    condition     = keys(aws_lambda_permission.this) == ["fn"] && aws_lambda_permission.this["fn"].source_arn == "arn:aws:events:ap-south-1:111111111111:rule/T-RULE" && aws_lambda_permission.this["fn"].statement_id == "AllowEventBridge-T-RULE"
    error_message = "lambda_permission 대상만 호출 권한"
  }
}

run "disabled" {
  command = plan

  variables {
    enabled = false
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.this) == 0 && length(aws_cloudwatch_event_target.this) == 0 && length(aws_lambda_permission.this) == 0
    error_message = "끄면 아무것도 없다"
  }
}
