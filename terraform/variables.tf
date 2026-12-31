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
variable "ami_id" {
  description = "Pinned Canonical Ubuntu Server AMI, resolved once by lab.ps1"
  type        = string
  validation {
    condition     = can(regex("^ami-[0-9a-f]{17}$", var.ami_id))
    error_message = "Supply one region-specific AMI ID."
  }
}
variable "ubuntu_release" {
  type    = string
  default = "26.04"
  validation {
    condition     = contains(["26.04", "24.04"], var.ubuntu_release)
    error_message = "Use 26.04 or explicitly choose 24.04 if unavailable."
  }
}
variable "client_cidr" {
  description = "One reviewer's public IPv4 address with /32"
  type        = string
  validation {
    condition     = can(cidrnetmask(var.client_cidr)) && endswith(var.client_cidr, "/32") && var.client_cidr != "0.0.0.0/32"
    error_message = "Allow only a single valid IPv4 address ending in /32."
  }
}
variable "vpc_cidr" {
  type    = string
  default = "10.74.0.0/16"
}
variable "instance_type" {
  type    = string
  default = "t3.micro"
  validation {
    condition     = contains(["t3.micro", "t3.small"], var.instance_type)
    error_message = "This amd64 lab supports t3.micro and t3.small."
  }
}
variable "disk_gb" {
  type    = number
  default = 12
  validation {
    condition     = var.disk_gb >= 12 && var.disk_gb <= 30 && floor(var.disk_gb) == var.disk_gb
    error_message = "Choose 12 to 30 GiB for this lab."
  }
}
variable "az" {
  type        = string
  default     = null
  description = "Optional available zone. By default select the first standard AZ."
}
