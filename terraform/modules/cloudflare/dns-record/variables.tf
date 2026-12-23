variable "zone_name" {
  description = "Cloudflare zone. 예: example.com"
  type        = string

  validation {
    condition     = length(trimspace(var.zone_name)) > 0
    error_message = "zone_name 이 비어 있다."
  }
}

variable "records" {
  description = "DNS 레코드. key = 논리 이름, name = FQDN (zone 또는 그 하위. 예: aps1-001.vpn.example.com)"
  type = map(object({
    name    = string
    type    = string
    content = string
    ttl     = optional(number, 60)
    proxied = optional(bool, false)
    comment = optional(string, "ManagedByTerraform")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(distinct([for r in values(var.records) : "${r.type} ${r.name}"])) == length(var.records)
    error_message = "같은 이름 / 종류의 레코드가 겹친다."
  }
  validation {
    condition     = alltrue([for r in values(var.records) : r.name == var.zone_name || endswith(r.name, ".${var.zone_name}")])
    error_message = "레코드 이름이 zone_name 안에 있지 않다 (FQDN 으로, zone 또는 그 하위)."
  }
}
