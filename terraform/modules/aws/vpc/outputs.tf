output "id" {
  description = "VPC ID"
  value       = aws_vpc.this.id
}

output "arn" {
  description = "VPC ARN"
  value       = aws_vpc.this.arn
}

output "cidr_block" {
  description = "VPC CIDR"
  value       = aws_vpc.this.cidr_block
}
