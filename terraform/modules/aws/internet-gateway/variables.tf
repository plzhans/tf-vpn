variable "name" {
  description = "Internet Gateway 이름 (Name 태그)"
  type        = string
}

variable "vpc_id" {
  description = "붙일 VPC ID"
  type        = string
}

variable "tags" {
  description = "태그"
  type        = map(string)
  default     = {}
  nullable    = false
}
