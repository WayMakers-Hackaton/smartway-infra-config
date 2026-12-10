provider "aws" {
  region              = var.region
  allowed_account_ids = [var.expected_account_id]
  default_tags {
    tags = merge(var.additional_tags, {
      Owner               = var.owner
      ManagedBy           = "Terraform"
      Project             = "SmartWay"
      Environment         = coalesce(var.tag_environment, var.environment)
      SmartWayEnvironment = var.environment
    })
  }
}
locals {
  name    = "smartway-${var.environment}"
  network = data.terraform_remote_state.network.outputs.network
}
data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket       = var.network_state_bucket
    key          = var.network_state_key
    region       = var.region
    use_lockfile = true
    encrypt      = true
  }
}
module "security" {
  source            = "../../modules/security"
  name              = local.name
  vpc_id            = local.network.vpc_id
  endpoints_sg      = local.network.endpoints_sg
  s3_prefix_list_id = local.network.s3_prefix_list_id
}
module "registry" {
  source       = "../../modules/registry"
  name         = "${local.name}-backend"
  force_delete = var.force_delete_images
}
module "database" {

  source                    = "../../modules/database"
  name                      = local.name
  subnets                   = local.network.db_subnets
  sg                        = module.security.db_sg
  multi_az                  = var.multi_az
  instance_class            = var.db_instance_class
  engine_version            = var.db_engine_version
  retention                 = var.backup_retention
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.final_snapshot_identifier
}
resource "aws_acm_certificate" "this" {

  count             = var.domain_name != null && var.certificate_arn == null ? 1 : 0
  domain_name       = var.domain_name
  validation_method = "DNS"
  lifecycle {
    create_before_destroy = true

  }
}
resource "aws_route53_record" "validation" {

  for_each = var.domain_name != null && var.certificate_arn == null && var.hosted_zone_id != null ? { for d in aws_acm_certificate.this[0].domain_validation_options : d.domain_name => d } : {}
  zone_id  = var.hosted_zone_id
  name     = each.value.resource_record_name
  type     = each.value.resource_record_type
  records  = [each.value.resource_record_value]
  ttl      = 60
}
resource "aws_acm_certificate_validation" "this" {

  count                   = var.domain_name != null && var.certificate_arn == null ? 1 : 0
  certificate_arn         = aws_acm_certificate.this[0].arn
  validation_record_fqdns = [for r in aws_route53_record.validation : r.fqdn]
}
module "application" {

  count                    = var.enable_application ? 1 : 0
  source                   = "../../modules/application"
  frontend_origin          = var.frontend_origin
  database_initialization  = var.database_initialization
  database_bootstrap_image = var.database_bootstrap_image_digest == null ? null : "${module.registry.url}@${var.database_bootstrap_image_digest}"
  migration_command        = var.migration_command
  migration_entrypoint     = var.migration_entrypoint
  migration_environment    = var.migration_environment
  start_service            = var.start_service
  name                     = local.name
  region                   = var.region
  vpc_id                   = local.network.vpc_id
  public_subnets           = local.network.public_subnets
  private_subnets          = local.network.app_subnets
  alb_sg                   = module.security.alb_sg
  app_sg                   = module.security.app_sg
  repository_arn           = module.registry.arn
  image                    = "${module.registry.url}@${var.image_digest}"
  certificate_arn          = var.certificate_arn != null ? var.certificate_arn : try(aws_acm_certificate_validation.this[0].certificate_arn, null)
  db_host                  = module.database.address
  master_secret            = module.database.master_secret
  app_secret               = module.database.app_secret
  cpu                      = var.cpu
  memory                   = var.memory
  desired_count            = var.desired_count
  max_count                = var.max_count
  log_retention            = var.log_retention
  deletion_protection      = var.deletion_protection
  depends_on               = [module.security]
}
resource "aws_route53_record" "api" {

  count   = var.enable_application && var.domain_name != null && var.hosted_zone_id != null ? 1 : 0
  zone_id = var.hosted_zone_id
  name    = var.domain_name
  type    = "A"
  alias {

    name                   = module.application[0].alb_dns
    zone_id                = module.application[0].alb_zone
    evaluate_target_health = true


  }
}
module "operations" {
  enable_notifications = var.enable_notifications
  enable_budget        = var.enable_budget

  source      = "../../modules/operations"
  name        = local.name
  environment = var.environment
  email       = var.alert_email
  budget_usd  = var.budget_usd
  db_id       = module.database.identifier
  app = var.enable_application ? {
    cluster    = module.application[0].cluster, service = module.application[0].service,
    alb_suffix = module.application[0].alb_suffix, target_suffix = module.application[0].target_suffix
  } : null
}
module "ci" {

  count                = var.enable_ci ? 1 : 0
  source               = "../../modules/ci"
  promotion_source_arn = var.promotion_source_arn
  name                 = local.name
  oidc_provider_arn    = var.oidc_provider_arn
  publish_subjects     = var.publish_subjects
  infra_subjects       = var.infra_subjects
  infra_policy_arn     = var.infra_policy_arn
  repository_arn       = module.registry.arn
}
resource "terraform_data" "requirements" {

  lifecycle {
    precondition {
      condition     = !var.start_service || (var.backup_retention >= 7 && var.deletion_protection && !var.skip_final_snapshot)
      error_message = "Serving production requires backups, deletion protection and a final snapshot. Stop the service before cleanup."
    }

    precondition {
      condition     = !var.enable_application || var.database_initialization != "startup" || (var.database_bootstrap_image_digest != null && var.desired_count == 1 && var.max_count == 1)
      error_message = "Startup SQL requires its bootstrap image and a single task to avoid concurrent seeding."
    }

    precondition {
      condition     = local.network.region == var.region && local.network.account_id == var.expected_account_id && sort(local.network.azs) == sort(var.azs)
      error_message = "Environment and shared network must use the same AWS account, region and AZs."
    }

    precondition {
      condition     = var.availability_mode == "mvp" || var.enable_notifications
      error_message = "Production requires a notification channel to remain enabled."
    }

    precondition {
      condition     = var.availability_mode == "mvp" || var.enable_budget
      error_message = "Production requires budget alerts to remain enabled."
    }

    precondition {
      condition     = var.environment == "production"
      error_message = "This state root only accepts environment=production."
    }
    precondition {
      condition     = !var.enable_application || var.database_initialization == "startup" || length(var.migration_command) > 0
      error_message = "Supply the actual backend migration command before enabling the application."
    }


    precondition {

      condition     = !var.enable_application || (var.image_digest != null && var.domain_name != null)
      error_message = "Starting the application requires an immutable published image and a validated HTTPS certificate."


    }
    precondition {

      condition     = var.skip_final_snapshot || var.final_snapshot_identifier != null
      error_message = "Supply a unique final snapshot identifier or explicitly skip the final snapshot."


    }
    precondition {

      condition     = var.availability_mode == "mvp" || (var.desired_count >= 2 && var.multi_az && var.deletion_protection && !var.skip_final_snapshot && var.backup_retention >= 7)
      error_message = "Production requires at least 2 tasks, Multi-AZ, deletion protection, final snapshot and 7 days of backups."


    }
    precondition {

      condition     = !var.enable_ci || (var.oidc_provider_arn != null && var.infra_policy_arn != null && length(var.publish_subjects) > 0 && length(var.infra_subjects) > 0)
      error_message = "CI requires an existing OIDC provider, reviewed scoped infra policy and exact authorized subjects."


    }
    precondition {

      condition     = var.max_count >= var.desired_count && var.desired_count >= 1
      error_message = "Autoscaling max must be at least desired_count, which must be positive."


    }


  }
}
