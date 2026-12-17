output "route_tables" {
  description = "key → { id }"
  value       = { for k, v in aws_route_table.this : k => { id = v.id } }
}
