output "name" {
  description = "Instance profile 이름"
  value       = aws_iam_instance_profile.this.name
}

output "arn" {
  description = "Instance profile ARN"
  value       = aws_iam_instance_profile.this.arn
}
