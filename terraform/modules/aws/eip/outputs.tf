output "allocation_id" {
  description = "EIP allocation ID"
  value       = aws_eip.this.allocation_id
}

output "public_ip" {
  description = "EIP 퍼블릭 IP"
  value       = aws_eip.this.public_ip
}
