output "vpc_ids" {
  value = { for k, m in module.vpc : k => m.vpc_id }
}

output "vpc_cidrs" {
  value = { for k, m in module.vpc : k => m.vpc_cidr }
}

output "igw_ids" {
  value = { for k, m in module.vpc : k => m.igw_id }
}

output "public_subnet_ids" {
  description = "VPC key → AZ 접미사 → 퍼블릭 서브넷 ID (라우트 / 연결이 끝난 뒤 나온다)"
  value       = { for k, m in module.vpc : k => m.public_subnet_ids }
}
