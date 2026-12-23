output "parameters" {
  description = "생성된 파라미터 (key = 논리 이름 → name, arn). 예: parameters[\"server-private-key\"].name"
  value       = module.parameter.parameters
}
