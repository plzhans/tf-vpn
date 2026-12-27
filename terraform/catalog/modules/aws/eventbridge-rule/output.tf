output "rule_name" {
  value = one(aws_cloudwatch_event_rule.this[*].name)
}

output "rule_arn" {
  value = one(aws_cloudwatch_event_rule.this[*].arn)
}

output "target_ids" {
  value = { for k, t in aws_cloudwatch_event_target.this : k => t.target_id }
}
