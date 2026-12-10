mock_provider "aws" {}

run "production_scope" {
  command = plan
  variables {
    expected_account_id = "794196173640"
  }

  assert {
    condition     = jsondecode(aws_iam_role.production.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:WayMakers-Hackaton@366505845/smartway-backend@1488896852:environment:production"
    error_message = "Only the immutable backend identity in the production Environment may assume this role."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_iam_role_policy.production.policy).Statement :
      !contains(statement.Action, "ecs:UpdateService") || statement.Resource == "arn:aws:ecs:us-east-1:794196173640:service/smartway-production/smartway-production"
    ])
    error_message = "CI may update only the existing production ECS service."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_iam_role_policy.production.policy).Statement :
      !contains(statement.Action, "s3:DeleteObject") || statement.Resource == "arn:aws:s3:::smartway-tfstate-794196173640-us-east-1/production/terraform.tfstate.tflock"
    ])
    error_message = "CI may delete only its production state lock, never data or state objects."
  }

  assert {
    condition = alltrue(flatten([
      for statement in jsondecode(aws_iam_role_policy.production.policy).Statement : [
        for action in statement.Action :
        !contains(["iam:CreateRole", "iam:PutRolePolicy", "secretsmanager:GetSecretValue", "ecs:DeregisterTaskDefinition", "rds:DeleteDBInstance", "s3:DeleteBucket"], action)
      ]
    ]))
    error_message = "The rollout role must not manage IAM, read database passwords, or destroy retained infrastructure."
  }
}
