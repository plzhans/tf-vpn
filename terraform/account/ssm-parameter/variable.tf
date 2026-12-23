variable "parameters" {
  description = "key(논리 이름) → SSM 파라미터. ssm_*.hcl 의 locals.parameter 를 합친 것"
  type = map(object({
    name        = string
    description = optional(string)
    type        = optional(string, "String")
    value       = optional(string)
    retain      = optional(bool, false)
    write_only  = optional(bool, false)
    generate    = optional(bool, false)
    tags        = optional(map(string), {})
  }))
}
