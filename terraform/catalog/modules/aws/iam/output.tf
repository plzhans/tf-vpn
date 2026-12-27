output "roles" {
  description = "key → { name, arn }"
  value       = { for k, v in aws_iam_role.this : k => { name = v.name, arn = v.arn } }
}

output "instance_profiles" {
  description = "key → { name, arn, role }"
  value       = { for k, v in aws_iam_instance_profile.this : k => { name = v.name, arn = v.arn, role = v.role } }
}
