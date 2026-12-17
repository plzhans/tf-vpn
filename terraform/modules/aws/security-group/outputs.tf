output "security_groups" {
  description = "key → { id, arn }"
  value       = { for k, v in aws_security_group.this : k => { id = v.id, arn = v.arn } }
}
