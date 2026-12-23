output "log_groups" {
  description = "key → { name, arn }"
  value       = { for k, v in aws_cloudwatch_log_group.this : k => { name = v.name, arn = v.arn } }
}
