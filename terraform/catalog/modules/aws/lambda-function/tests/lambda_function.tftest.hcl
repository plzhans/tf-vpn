mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/T-ROLE" }
  }
  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:ap-south-1:111111111111:function:T-LMD" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:ap-south-1:111111111111:log-group:/T/LMD" }
  }
}

variables {
  function_name         = "T-LMD"
  filename              = "fn.zip"
  environment_variables = { A = "1" }
  policy_statements     = [{ actions = ["ssm:DeleteParameter"], resources = ["arn:aws:ssm:::parameter/X/*"] }]
}

run "function" {
  command = apply

  assert {
    condition     = aws_lambda_function.this[0].handler == "handler.handler" && aws_lambda_function.this[0].runtime == "python3.13" && aws_lambda_function.this[0].architectures[0] == "arm64"
    error_message = "기본값은 지금 값"
  }

  assert {
    condition     = aws_cloudwatch_log_group.this[0].name == "/aws/lambda/T-LMD" && aws_cloudwatch_log_group.this[0].retention_in_days == 1
    error_message = "로그 그룹 기본 이름, 보관 1일"
  }

  assert {
    condition     = aws_iam_role.this[0].name == "T-LMD-role" && aws_iam_role_policy.this[0].name == "T-LMD-inline"
    error_message = "역할 / 정책 기본 이름"
  }

  assert {
    condition = (
      jsondecode(aws_iam_role_policy.this[0].policy).Statement[0].Resource[0] == "arn:aws:logs:ap-south-1:111111111111:log-group:/T/LMD:*"
      && jsondecode(aws_iam_role_policy.this[0].policy).Statement[1].Action[0] == "ssm:DeleteParameter"
    )
    error_message = "자기 로그 그룹 쓰기 + 준 권한"
  }

  assert {
    condition     = aws_lambda_function.this[0].environment[0].variables.A == "1" && length(aws_lambda_function.this[0].vpc_config) == 0
    error_message = "환경 변수, VPC 연결 없음"
  }
}

run "existing_role" {
  command = plan

  variables {
    role_arn = "arn:aws:iam::111111111111:role/OTHER"
  }

  assert {
    condition     = length(aws_iam_role.this) == 0 && length(aws_iam_role_policy.this) == 0 && aws_lambda_function.this[0].role == "arn:aws:iam::111111111111:role/OTHER"
    error_message = "역할을 주면 만들지 않는다"
  }
}

run "disabled" {
  command = plan

  variables {
    enabled = false
  }

  assert {
    condition     = length(aws_lambda_function.this) == 0 && length(aws_iam_role.this) == 0 && length(aws_cloudwatch_log_group.this) == 0
    error_message = "끄면 아무것도 없다"
  }
}
