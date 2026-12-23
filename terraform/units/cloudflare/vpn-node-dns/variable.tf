variable "zone_name" {
  description = "Cloudflare zone (VPN_NODE_DOMAIN 의 마지막 두 라벨, 또는 CLOUDFLARE_ZONE)"
  type        = string
}

variable "records" {
  description = "이 리전 노드의 A 레코드 (terragrunt.hcl). 노드 key → 레코드. 노드가 없는 리전은 빈 map"
  type = map(object({
    name    = string
    type    = string
    content = string
    ttl     = number
    proxied = bool
    comment = string
  }))
}
