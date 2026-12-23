variable "regions" {
  description = "key → 켤 opt-in 리전"
  type = map(object({
    region_name = string
  }))
  default = {}

  validation {
    condition     = alltrue([for r in values(var.regions) : can(regex("^[a-z]{2}-[a-z]+-[0-9]$", r.region_name))])
    error_message = "region_name 은 ap-south-2 같은 리전 이름"
  }
}
