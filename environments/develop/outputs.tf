output "ecr_url" {
  value = module.registry.url
}
output "database_address" {
  value = module.database.address
}
output "app_secret_arn" {
  value = module.database.app_secret
}
output "master_secret_arn" {
  value = module.database.master_secret
}
output "private_subnets" {
  value = local.network.app_subnets
}
output "app_security_group" {
  value = module.security.app_sg
}
output "cluster" {
  value = try(module.application[0].cluster, null)
}
output "service" {
  value = try(module.application[0].service, null)
}
output "migration_task" {
  value = try(module.application[0].migration_task, null)
}
output "publish_role" {
  value = try(module.ci[0].publish_role, null)
}
output "infra_role" {
  value = try(module.ci[0].infra_role, null)
}

output "task_definition" {
  value = try(module.application[0].api_task, null)
}
output "api_url" {
  value = var.domain_name == null ? null : "https://${var.domain_name}"
}

output "database_bootstrap_task" {
  value = try(module.application[0].database_bootstrap_task, null)
}

output "vpc_id" { value = local.network.vpc_id }
