variable "project" {
  type    = string
  default = "shipcheck-tf-lab"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}-lab$", var.project))
    error_message = "Use a short lowercase project name ending in -lab."
  }
}
variable "region" {
  type    = string
  default = "ap-south-1"
  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]+$", var.region))
    error_message = "Enter a standard AWS Region."
  }
}
variable "account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Use the 12-digit account ID returned by STS."
  }
}
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]
  default_tags {
    tags = {
      Project     = var.project
      Environment = "test"
      ManagedBy   = "Terraform"
    }
  }
}
