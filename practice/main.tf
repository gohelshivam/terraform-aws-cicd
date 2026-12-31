# Optional exercise. Only built-in terraform_data and local state, no AWS or external provider.
terraform {
  required_version = ">= 1.17.3, < 2.0.0"
}
variable "release" {
  type    = string
  default = "shipcheck-v1"
}
resource "terraform_data" "release" {
  input = var.release
}
output "release" {
  value = terraform_data.release.output
}
