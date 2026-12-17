output "id" {
  description = "보안 그룹 ID"
  value       = aws_security_group.this.id
}

output "arn" {
  description = "보안 그룹 ARN"
  value       = aws_security_group.this.arn
}
