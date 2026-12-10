mock_provider "aws" {}
variables {
  region              = "us-east-1"
  expected_account_id = "123456789012"
  azs                 = ["us-east-1a", "us-east-1b"]
  endpoint_az_count   = 1
}
run "shared_subnets_for_both_environments" {
  command = plan
  assert {
    condition     = length(module.network.app_subnets) == 2 && length(module.network.db_subnets) == 2 && length(module.network.public_subnets) == 2
    error_message = "Shared VPC must expose public, app and DB subnets in two AZs."
  }
}
run "reject_invalid_account" {
  command = plan
  variables { expected_account_id = "invalid" }
  expect_failures = [var.expected_account_id]
}
