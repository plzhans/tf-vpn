output "roles" {
  description = "key → { name, arn }"
  value       = { for k, v in aws_iam_service_linked_role.this : k => { name = v.name, arn = v.arn } }
}
