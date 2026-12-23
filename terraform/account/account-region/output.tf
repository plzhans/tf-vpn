output "regions" {
  description = "켠 opt-in 리전 (key → { region_name, opt_status })"
  value       = module.account_region.regions
}
