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
# Local plan-only fixtures, not a selected deployment region/account.
mock_provider "aws" {
  mock_resource "aws_db_instance" {
    defaults = {
      master_user_secret = [{
        secret_arn    = "arn:aws:secretsmanager:us-east-1:123456789012:secret:test-owner-abcdef"
        kms_key_id    = "arn:aws:kms:us-east-1:123456789012:key/00000000-0000-0000-0000-000000000000"
        secret_status = "active"
      }]
    }
  }
}
variables {
  network_state_bucket            = "test-state-bucket"
  enable_application              = false
  start_service                   = false
  enable_ci                       = false
  database_initialization         = "migration"
  database_bootstrap_image_digest = null
  image_digest                    = null
  domain_name                     = null
  certificate_arn                 = null
  hosted_zone_id                  = null
  desired_count                   = 1
  max_count                       = 3
  enable_budget                   = true
  enable_notifications            = true
  region                          = "us-east-1"
  azs                             = ["us-east-1a", "us-east-1b"]
  environment                     = "develop"
  expected_account_id             = "123456789012"
  tag_environment                 = "dev"
  budget_usd                      = 1
  skip_final_snapshot             = false
  final_snapshot_identifier       = "test-only-final-snapshot"
}
run "foundation_does_not_start_application" {
  command = plan
  assert {
    condition     = length(module.application) == 0
    error_message = "Bootstrap must not create an application without image and HTTPS."
  }
}

run "reject_invalid_account_id" {
  command = plan
  variables {
    expected_account_id = "invalid-account"
  }
  expect_failures = [var.expected_account_id]
}

run "reject_production_in_develop_state" {
  command = plan
  variables {
    environment = "production"
  }
  expect_failures = [terraform_data.requirements]
}

run "temporary_develop_without_monthly_budget" {
  command = plan
  variables {
    enable_budget = false
    budget_usd    = null
  }
  assert {
    condition     = length(module.application) == 0
    error_message = "Temporary test must keep the application disabled."
  }
}

run "temporary_develop_without_sns" {
  command = plan
  variables {
    enable_budget        = false
    budget_usd           = null
    enable_notifications = false
  }
  assert {
    condition     = length(module.application) == 0
    error_message = "Temporary test must keep the application disabled."
  }
}

run "startup_initialization_without_migration" {
  command = plan
  override_resource {
    target          = module.application[0].aws_ecs_task_definition.database_bootstrap[0]
    override_during = plan
    values = {
      arn = "arn:aws:ecs:us-east-1:123456789012:task-definition/test-database-bootstrap:1"
    }
  }
  variables {
    enable_application              = true
    start_service                   = false
    database_initialization         = "startup"
    database_bootstrap_image_digest = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    image_digest                    = "sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    domain_name                     = "smartway-develop.example.test"
    certificate_arn                 = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
    desired_count                   = 1
    max_count                       = 1
    migration_command               = []
  }
  assert {
    condition     = module.application[0].migration_task == null && module.application[0].database_bootstrap_task != null
    error_message = "Startup mode must provision a login bootstrap task and no migration task."
  }
}

run "reject_startup_without_bootstrap_image" {
  command = plan
  variables {
    enable_application      = true
    database_initialization = "startup"
    image_digest            = "sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    domain_name             = "smartway-develop.example.test"
    certificate_arn         = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
    desired_count           = 1
    max_count               = 1
  }
  expect_failures = [terraform_data.requirements]
}
