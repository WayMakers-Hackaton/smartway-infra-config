provider "aws" {
  region              = var.region
  allowed_account_ids = [var.expected_account_id]
  default_tags {
    tags = { Owner = var.owner, ManagedBy = "Terraform", Project = "SmartWay", Environment = var.tag_environment, SmartWayEnvironment = "shared" }
  }
}
module "network" {
  source            = "../../modules/network"
  name              = "smartway-shared"
  region            = var.region
  cidr              = var.cidr
  azs               = var.azs
  endpoint_az_count = var.endpoint_az_count
}
output "network" {
  value = {
    account_id        = var.expected_account_id
    region            = var.region
    azs               = var.azs
    vpc_id            = module.network.vpc_id
    public_subnets    = module.network.public_subnets
    app_subnets       = module.network.app_subnets
    db_subnets        = module.network.db_subnets
    endpoints_sg      = module.network.endpoints_sg
    s3_prefix_list_id = module.network.s3_prefix_list_id
    endpoint_ids      = module.network.endpoint_ids
    endpoint_az_count = var.endpoint_az_count
  }
}
