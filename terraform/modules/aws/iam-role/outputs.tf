output "name" {
  description = "IAM 역할 이름"
  value       = aws_iam_role.this.name
}

output "arn" {
  description = "IAM 역할 ARN"
  value       = aws_iam_role.this.arn
}
