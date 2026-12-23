variable "regions" {
  description = "켤 리전 후보. region_*.hcl 의 locals.account_region 을 합친 것 (env.hcl vpn.regions)"
  type = map(object({
    region_name = string
  }))
}
