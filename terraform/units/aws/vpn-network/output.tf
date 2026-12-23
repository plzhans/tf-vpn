output "vpc_id" {
  description = "노드 VPC id. 기본 리전은 vpc 유닛 VPC. 안 켠 리전은 null"
  value       = local.vpc_id
}

output "subnet_ids" {
  description = "노드 서브넷 id (노드 타입을 파는 AZ 마다 하나)"
  value       = local.subnet_ids
}

output "security_group_ids" {
  description = "노드 key → 보안 그룹 id"
  value       = local.security_group_ids
}
