mock_provider "aws" {
  mock_data "aws_availability_zones" { defaults = { names = ["ap-south-1a", "ap-south-1b"] } }
  mock_data "aws_ami" { defaults = { id = "ami-0123456789abcdef0" } }
  mock_data "aws_iam_instance_profile" { defaults = { name = "shipcheck-tf-lab-host" } }
}
variables {
  account_id  = "123456789012"
  client_cidr = "203.0.113.55/32"
  ami_id      = "ami-0123456789abcdef0"
}
run "lab_plan" {
  command = plan
  assert {
    condition     = aws_ssm_parameter.target.name == "/shipcheck-tf-lab/target" && output.ecr_repository == "shipcheck-tf-lab-app"
    error_message = "The app coordinates must point to the lab."
  }
  assert {
    condition     = output.deployment_document == "shipcheck-tf-lab-deploy" && output.region == "ap-south-1"
    error_message = "Deployment contract drifted."
  }
}
run "forbid_public_http" {
  command = plan
  variables { client_cidr = "0.0.0.0/0" }
  expect_failures = [var.client_cidr]
}
run "reject_non_lab_name" {
  command = plan
  variables { project = "production" }
  expect_failures = [var.project]
}
run "reject_expensive_instance" {
  command = plan
  variables { instance_type = "m5.4xlarge" }
  expect_failures = [var.instance_type]
}
