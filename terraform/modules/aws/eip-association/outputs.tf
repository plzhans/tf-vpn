output "id" {
  description = "EIP association ID"
  value       = aws_eip_association.this.id
}

output "public_ip" {
  description = "연결된 퍼블릭 IP"
  value       = aws_eip_association.this.public_ip
}
