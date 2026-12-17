output "internet_gateways" {
  description = "key → { id }"
  value       = { for k, v in aws_internet_gateway.this : k => { id = v.id } }
}
