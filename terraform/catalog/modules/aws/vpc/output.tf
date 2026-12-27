output "vpc_id" {
  value = local.vpc_id
}

output "vpc_cidr" {
  description = "이 모듈이 맡은 대역 (기존 VPC 면 붙인 보조 대역)"
  value       = var.cidr
}

output "igw_id" {
  value = local.igw_id
}

output "public_subnet_ids" {
  description = "서브넷 key → ID (라우트 연결 뒤에 나온다)"
  value       = { for k, s in aws_subnet.public : k => s.id }
  depends_on  = [aws_route.public_internet, aws_route_table_association.public]
}
