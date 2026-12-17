output "vpcs" {
  description = "key → { id, arn, cidr_block }"
  value       = { for k, v in aws_vpc.this : k => { id = v.id, arn = v.arn, cidr_block = v.cidr_block } }
}
