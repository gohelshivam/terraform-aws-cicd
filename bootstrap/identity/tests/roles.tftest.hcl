mock_provider "aws" {}
variables {
  account_id = "123456789012"
  bucket     = "shipcheck-tf-lab-123456789012-ap-south-1-tf"
}
run "local_only" {
  command = plan
  assert {
    condition     = length(aws_iam_role.ci) == 0
    error_message = "No CI trust for a local deployment."
  }
}
run "github" {
  command = plan
  variables { github_subject = "repo:example@123/shipcheck@456:ref:refs/heads/main" }
  assert {
    condition     = length(aws_iam_role.ci) == 3 && local.subjects.apply == "repo:example@123/shipcheck@456:environment:terraform-apply"
    error_message = "Apply must use the protected environment."
  }
}
run "reject_pull_requests" {
  command = plan
  variables { github_subject = "repo:example/shipcheck:pull_request" }
  expect_failures = [var.github_subject]
}
