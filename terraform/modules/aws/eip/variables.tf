variable "name" {
  description = "EIP 이름 (Name 태그)"
  type        = string
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
