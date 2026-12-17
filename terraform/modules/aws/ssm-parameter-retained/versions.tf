terraform {
  required_version = ">= 1.11" # value_wo (write-only)

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
