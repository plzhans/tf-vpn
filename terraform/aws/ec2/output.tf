output "ec2s" {
  description = "생성된 EC2 (key = 논리 이름)"
  value       = module.ec2
}

output "eip_associations" {
  description = "EIP 연결 (key = 논리 이름)"
  value       = module.eip_association
}
