output "parameters" {
  description = "key → { name, arn }. 예: parameters[\"server-private-key\"].name"
  value       = { for k, v in merge(aws_ssm_parameter.this, aws_ssm_parameter.retained) : k => { name = v.name, arn = v.arn } }
}
