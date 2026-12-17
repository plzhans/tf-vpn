output "roles" {
  description = "생성된 IAM 역할 (key = 논리 이름)"
  value       = module.iam_role
}

output "instance_profiles" {
  description = "생성된 instance profile (key = 논리 이름)"
  value       = module.iam_instance_profile
}
