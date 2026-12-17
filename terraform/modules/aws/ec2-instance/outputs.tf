output "id" {
  description = "인스턴스 ID"
  value       = aws_instance.this.id
}

output "arn" {
  description = "인스턴스 ARN"
  value       = aws_instance.this.arn
}

output "private_ip" {
  description = "프라이빗 IP"
  value       = aws_instance.this.private_ip
}
