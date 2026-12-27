locals {
  count          = var.enabled ? 1 : 0
  role_count     = var.enabled && var.role_arn == null ? 1 : 0
  log_count      = var.enabled && var.create_log_group ? 1 : 0
  log_group_name = coalesce(var.log_group_name, "/aws/lambda/${var.function_name}")
  role_name      = coalesce(var.role_name, "${var.function_name}-role")
  role_arn       = var.role_arn != null ? var.role_arn : one(aws_iam_role.this[*].arn)

  statements = concat(
    local.log_count > 0 ? [{
      sid       = "Logs"
      actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      resources = ["${one(aws_cloudwatch_log_group.this[*].arn)}:*"]
    }] : [],
    var.policy_statements,
  )
}

# Lambda 가 직접 만들면 보관 기한이 없고 destroy 뒤에도 남는다
resource "aws_cloudwatch_log_group" "this" {
  count = local.log_count

  name              = local.log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = var.log_kms_key_arn

  tags = var.tags
}

resource "aws_iam_role" "this" {
  count = local.role_count

  name        = local.role_name
  description = var.role_description

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "this" {
  count = local.role_count > 0 && length(local.statements) > 0 ? 1 : 0

  name = coalesce(var.policy_name, "${var.function_name}-inline")
  role = aws_iam_role.this[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for s in local.statements : merge(
        { Effect = "Allow", Action = s.actions, Resource = s.resources },
        s.sid == null ? {} : { Sid = s.sid },
      )
    ]
  })
}

resource "aws_lambda_function" "this" {
  count = local.count

  function_name    = var.function_name
  description      = var.description
  role             = local.role_arn
  filename         = var.filename
  s3_bucket        = var.s3_bucket
  s3_key           = var.s3_key
  source_code_hash = var.source_code_hash
  handler          = var.handler
  runtime          = var.runtime
  architectures    = [var.architecture]
  memory_size      = var.memory_size
  timeout          = var.timeout

  dynamic "environment" {
    for_each = length(var.environment_variables) > 0 ? [var.environment_variables] : []
    content {
      variables = environment.value
    }
  }

  dynamic "vpc_config" {
    for_each = length(var.subnet_ids) > 0 ? [1] : []
    content {
      subnet_ids         = var.subnet_ids
      security_group_ids = var.security_group_ids
    }
  }

  logging_config {
    log_format = var.log_format
    log_group  = local.log_group_name
  }

  tracing_config {
    mode = var.tracing_mode
  }

  tags = var.tags

  depends_on = [aws_cloudwatch_log_group.this, aws_iam_role_policy.this]
}
