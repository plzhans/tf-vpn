output "parameters" {
  description = "key → { name, arn }. 예: parameters[\"server-private-key\"].name"
  value       = { for k, v in aws_ssm_parameter.this : k => { name = v.name, arn = v.arn } }
}
