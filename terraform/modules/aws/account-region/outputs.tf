output "regions" {
  description = "key → { region_name, opt_status }"
  value       = { for k, v in aws_account_region.this : k => { region_name = v.region_name, opt_status = v.opt_status } }
}
