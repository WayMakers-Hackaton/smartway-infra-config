terraform {
  required_version = "= 1.17.1"
  required_providers {
    aws = { source = "hashicorp/aws", version = "= 6.25.0" }
  }
  backend "s3" {}
}

variable "expected_account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "Supply the AWS account confirmed with STS."
  }
}

provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.expected_account_id]
  default_tags {
    tags = { Owner = "Alunos", Project = "SmartWay", ManagedBy = "Terraform", Environment = "prod" }
  }
}

locals {
  account    = var.expected_account_id
  bucket     = "arn:aws:s3:::smartway-tfstate-${local.account}-us-east-1"
  repository = "arn:aws:ecr:us-east-1:${local.account}:repository/smartway-production-backend"
  task       = "arn:aws:ecs:us-east-1:${local.account}:task-definition/smartway-production-api:*"
  service    = "arn:aws:ecs:us-east-1:${local.account}:service/smartway-production/smartway-production"
}

resource "aws_iam_role" "production" {
  name = "smartway-production-ci-deploy"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow", Action = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = "arn:aws:iam::${local.account}:oidc-provider/token.actions.githubusercontent.com" }
      Condition = { StringEquals = {
        "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        "token.actions.githubusercontent.com:sub" = "repo:WayMakers-Hackaton@366505845/smartway-backend@1488896852:environment:production"
      } }
    }]
  })
}

resource "aws_iam_role_policy" "production" {
  name = "smartway-production-image-rollout"
  role = aws_iam_role.production.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Sid = "StateBucketMetadata", Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"], Resource = local.bucket },
    { Sid = "ProductionStateAndPlans", Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject"], Resource = ["${local.bucket}/production/terraform.tfstate", "${local.bucket}/production/terraform.tfstate.tflock", "${local.bucket}/plans/production/*"] },
    { Sid = "ReadSharedNetwork", Effect = "Allow", Action = ["s3:GetObject"], Resource = "${local.bucket}/shared-network/terraform.tfstate" },
    { Sid = "ReleaseProductionLock", Effect = "Allow", Action = ["s3:DeleteObject"], Resource = "${local.bucket}/production/terraform.tfstate.tflock" },
    { Sid = "RegionalRefreshMetadata", Effect = "Allow", Action = [
      "ecs:DescribeTaskDefinition",
      "ec2:DescribeVpcs", "ec2:DescribeSubnets", "ec2:DescribeSecurityGroups", "ec2:DescribeSecurityGroupRules", "ec2:DescribeVpcEndpoints",
      "rds:DescribeDBInstances", "rds:DescribeDBSubnetGroups", "rds:ListTagsForResource",
      "elasticloadbalancing:DescribeLoadBalancers", "elasticloadbalancing:DescribeLoadBalancerAttributes", "elasticloadbalancing:DescribeListeners", "elasticloadbalancing:DescribeListenerAttributes", "elasticloadbalancing:DescribeTargetGroups", "elasticloadbalancing:DescribeTargetGroupAttributes", "elasticloadbalancing:DescribeTargetHealth", "elasticloadbalancing:DescribeTags",
      "application-autoscaling:DescribeScalableTargets", "application-autoscaling:DescribeScalingPolicies", "application-autoscaling:ListTagsForResource",
      "cloudwatch:DescribeAlarms", "cloudwatch:ListTagsForResource", "logs:DescribeLogGroups", "logs:ListTagsForResource", "logs:ListTagsLogGroup"
    ], Resource = "*", Condition = { StringEquals = { "aws:RequestedRegion" = "us-east-1" } } },
    { Sid = "ReadProductionECS", Effect = "Allow", Action = ["ecs:DescribeClusters", "ecs:DescribeServices", "ecs:ListTagsForResource"], Resource = ["arn:aws:ecs:us-east-1:${local.account}:cluster/smartway-production", local.service, "arn:aws:ecs:us-east-1:${local.account}:task-definition/smartway-production-*:*"] },
    { Sid = "ReadProductionRollout", Effect = "Allow", Action = ["ecs:ListServiceDeployments", "ecs:DescribeServiceDeployments", "ecs:DescribeServiceRevisions"], Resource = [local.service, "arn:aws:ecs:us-east-1:${local.account}:service-deployment/smartway-production/smartway-production/*", "arn:aws:ecs:us-east-1:${local.account}:service-revision/smartway-production/smartway-production/*"] },
    { Sid = "ReadExistingTaskRoles", Effect = "Allow", Action = ["iam:GetRole", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:GetRolePolicy"], Resource = ["arn:aws:iam::${local.account}:role/smartway-production-api-execution", "arn:aws:iam::${local.account}:role/smartway-production-migration-execution", "arn:aws:iam::${local.account}:role/smartway-production-application"] },
    { Sid = "ReadAppSecretMetadata", Effect = "Allow", Action = ["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy"], Resource = "arn:aws:secretsmanager:us-east-1:${local.account}:secret:smartway-production/app-database-*" },
    { Sid = "ReadDNS", Effect = "Allow", Action = ["route53:GetHostedZone", "route53:ListResourceRecordSets"], Resource = "arn:aws:route53:::hostedzone/Z05344512HXCGR0U0YRAP" },
    { Sid = "ECRLogin", Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*", Condition = { StringEquals = { "aws:RequestedRegion" = "us-east-1" } } },
    { Sid = "PublishAndRefreshProductionRepository", Effect = "Allow", Action = ["ecr:DescribeRepositories", "ecr:GetLifecyclePolicy", "ecr:ListTagsForResource", "ecr:DescribeImages", "ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage"], Resource = local.repository },
    { Sid = "RegisterOnlyProductionAPI", Effect = "Allow", Action = ["ecs:RegisterTaskDefinition", "ecs:TagResource"], Resource = local.task },
    { Sid = "UpdateOnlyProductionService", Effect = "Allow", Action = ["ecs:UpdateService"], Resource = local.service },
    { Sid = "PassOnlyAPIRoles", Effect = "Allow", Action = ["iam:PassRole"], Resource = ["arn:aws:iam::${local.account}:role/smartway-production-api-execution", "arn:aws:iam::${local.account}:role/smartway-production-application"], Condition = { StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" } } }
  ] })
}

output "deploy_role_arn" { value = aws_iam_role.production.arn }
