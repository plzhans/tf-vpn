output "id" {
  description = "서브넷 ID"
  value       = aws_subnet.this.id
}

output "cidr_block" {
  description = "서브넷 CIDR"
  value       = aws_subnet.this.cidr_block
}

output "availability_zone" {
  description = "가용 영역"
  value       = aws_subnet.this.availability_zone
}
