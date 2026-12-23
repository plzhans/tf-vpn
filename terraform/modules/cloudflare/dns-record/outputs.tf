output "zone_id" {
  description = "zone ID (zone_name 으로 조회한 값)"
  value       = data.cloudflare_zone.this.id
}

output "records" {
  description = "key → { id, hostname (FQDN), type, content }"
  value = { for k, r in cloudflare_dns_record.this : k => {
    id       = r.id
    hostname = r.name
    type     = r.type
    content  = r.content
  } }
}
