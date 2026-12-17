variable "name" {
  description = "Instance profile 이름"
  type        = string
}

variable "role" {
  description = "연결할 IAM 역할 이름"
  type        = string
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
