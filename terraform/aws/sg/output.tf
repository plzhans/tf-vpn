output "security_groups" {
  description = "생성된 보안 그룹 (key = 논리 이름)"
  value       = module.security_group
}
