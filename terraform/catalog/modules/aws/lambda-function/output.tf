output "function_name" {
  value = one(aws_lambda_function.this[*].function_name)
}

output "function_arn" {
  value = one(aws_lambda_function.this[*].arn)
}

output "invoke_arn" {
  value = one(aws_lambda_function.this[*].invoke_arn)
}

output "qualified_arn" {
  value = one(aws_lambda_function.this[*].qualified_arn)
}

output "role_arn" {
  value = var.enabled ? local.role_arn : null
}

output "role_name" {
  value = one(aws_iam_role.this[*].name)
}

output "log_group_name" {
  value = one(aws_cloudwatch_log_group.this[*].name)
}
