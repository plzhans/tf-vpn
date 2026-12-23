output "records" {
  description = "노드 key → { id, hostname, type, content }. hostname 이 클라이언트 Endpoint"
  value       = module.dns_record.records
}
