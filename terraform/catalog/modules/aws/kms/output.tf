output "key_arns" {
  description = "key → 키 ARN. 없으면 빈 map"
  value       = { for k, v in aws_kms_key.this : k => v.arn }
}
