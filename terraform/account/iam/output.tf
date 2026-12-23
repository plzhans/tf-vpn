output "service_linked_roles" {
  description = "key → { name, arn }"
  value       = module.iam_service_linked_role.roles
}
