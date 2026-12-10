override_data {
  target = data.terraform_remote_state.network
  values = {
    outputs = {
      network = {
        account_id        = "123456789012"
        region            = "us-east-1"
        azs               = ["us-east-1a", "us-east-1b"]
        vpc_id            = "vpc-00000000000000001"
        public_subnets    = ["subnet-00000000000000001", "subnet-00000000000000002"]
        app_subnets       = ["subnet-00000000000000003", "subnet-00000000000000004"]
        db_subnets        = ["subnet-00000000000000005", "subnet-00000000000000006"]
        endpoints_sg      = "sg-00000000000000001"
        s3_prefix_list_id = "pl-00000001"
      }
    }
  }
}
mock_provider "aws" {
  mock_resource "aws_db_instance" {
    defaults = {
      master_user_secret = [{ secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:test-owner-abcdef", kms_key_id = "arn:aws:kms:us-east-1:123456789012:key/test", secret_status = "active" }]
    }
  }
}
variables {
  region                          = "us-east-1"
  azs                             = ["us-east-1a", "us-east-1b"]
  environment                     = "production"
  expected_account_id             = "123456789012"
  network_state_bucket            = "test-state-bucket"
  enable_application              = false
  enable_waf                      = true
  start_service                   = false
  enable_ci                       = false
  enable_budget                   = false
  budget_usd                      = null
  enable_notifications            = false
  desired_count                   = 1
  max_count                       = 1
  multi_az                        = false
  backup_retention                = 7
  deletion_protection             = true
  skip_final_snapshot             = false
  final_snapshot_identifier       = "test-production-final"
  availability_mode               = "mvp"
  database_initialization         = "startup"
  image_digest                    = null
  database_bootstrap_image_digest = null
  domain_name                     = null
  certificate_arn                 = null
  hosted_zone_id                  = null
}
run "mvp_uses_shared_network" {
  command = plan
  assert {
    condition     = output.vpc_id == "vpc-00000000000000001" && length(module.application) == 0
    error_message = "MVP foundation must reuse the shared VPC and leave API stopped."
  }
}
run "reject_network_in_another_region" {
  command = plan
  variables { region = "us-west-2" }
  expect_failures = [terraform_data.requirements]
}
run "reject_ha_without_redundancy_and_alerts" {
  command = plan
  variables { availability_mode = "ha" }
  expect_failures = [terraform_data.requirements]
}
run "reject_parallel_startup_seed" {
  command = plan
  variables {
    enable_application              = true
    desired_count                   = 2
    max_count                       = 2
    database_bootstrap_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    image_digest                    = "sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    domain_name                     = "smartway.example.test"
    certificate_arn                 = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
  }
  expect_failures = [terraform_data.requirements]
}
run "mvp_stopped_application_with_waf" {
  command = plan
  variables {
    enable_application              = true
    database_bootstrap_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    image_digest                    = "sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    domain_name                     = "smartway.example.test"
    certificate_arn                 = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
  }
  assert {
    condition     = module.application[0].migration_task == null && aws_wafv2_web_acl.api[0].scope == "REGIONAL"
    error_message = "Startup mode must avoid a migration task and keep regional WAF enabled."
  }
  assert {
    condition     = module.application[0].autoscaling_min == 0 && module.application[0].autoscaling_max == 0
    error_message = "A stopped API must force both scaling bounds to zero, including existing services."
  }
  assert {
    condition     = module.application[0].availability_zone_rebalancing == "DISABLED"
    error_message = "Sequential startup rollout (maximumPercent=100) is incompatible with AZ rebalancing."
  }
}

run "reject_network_in_another_account" {
  command = plan
  variables { expected_account_id = "222222222222" }
  expect_failures = [terraform_data.requirements]
}

run "reject_serving_without_backups" {
  command = plan
  variables {
    enable_application              = true
    start_service                   = true
    backup_retention                = 0
    database_bootstrap_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    image_digest                    = "sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    domain_name                     = "smartway.example.test"
    certificate_arn                 = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
  }
  expect_failures = [terraform_data.requirements]
}

run "authorized_mvp_without_waf_can_run_one_task" {
  command = plan
  variables {
    enable_application              = true
    start_service                   = true
    enable_waf                      = false
    database_bootstrap_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    image_digest                    = "sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    domain_name                     = "smartway.example.test"
    certificate_arn                 = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
  }
  assert {
    condition     = length(aws_wafv2_web_acl.api) == 0 && length(aws_wafv2_web_acl_association.api) == 0 && module.application[0].autoscaling_min == 1 && module.application[0].autoscaling_max == 1
    error_message = "The explicitly authorized MVP without WAF must keep its single application task enabled."
  }
}
