variable "region" {
  type = string
}
variable "azs" {

  type = list(string)
  validation {
    condition     = length(var.azs) == 2 && length(distinct(var.azs)) == 2
    error_message = "Provide two distinct availability zones in the chosen region."
  }
}
variable "environment" {

  type = string
  validation {
    condition     = contains(["develop", "production"], var.environment)
    error_message = "Use develop or production."
  }
}
variable "enable_budget" {
  description = "Enable monthly cost alerts once budget and recipient are supplied."
  type        = bool
  default     = false
}
variable "budget_usd" {
  type    = number
  default = null
  validation {
    condition     = var.enable_budget ? (var.budget_usd == null ? false : var.budget_usd > 0) : true
    error_message = "Provide a positive budget_usd when enable_budget is true."
  }
}
variable "alert_email" {
  type    = string
  default = null
}
variable "enable_application" {
  type    = bool
  default = false
}
variable "image_digest" {
  type    = string
  default = null
  validation {
    condition     = var.image_digest == null ? true : can(regex("^sha256:[0-9a-f]{64}$", var.image_digest))
    error_message = "Use a verified ECR digest sha256:..., never a mutable tag."
  }
}
variable "certificate_arn" {
  type    = string
  default = null
}
variable "domain_name" {
  type    = string
  default = null
}
variable "hosted_zone_id" {
  type    = string
  default = null
}
variable "cpu" {
  type    = number
  default = 512
}
variable "memory" {
  type    = number
  default = 1024
}
variable "desired_count" {
  type    = number
  default = 1
}
variable "max_count" {
  type    = number
  default = 1
}
variable "log_retention" {
  type    = number
  default = 30
}
variable "multi_az" {
  type    = bool
  default = false
}
variable "db_instance_class" {
  type    = string
  default = "db.t4g.micro"
}
variable "db_engine_version" {
  type    = string
  default = "17"
}
variable "backup_retention" {
  type    = number
  default = 7
}
variable "deletion_protection" {
  type    = bool
  default = true
}
variable "skip_final_snapshot" {
  type    = bool
  default = false
}
variable "final_snapshot_identifier" {
  type    = string
  default = null
}
variable "enable_ci" {
  type    = bool
  default = false
}
variable "oidc_provider_arn" {
  type    = string
  default = null
}
variable "publish_subjects" {
  type    = list(string)
  default = []
  validation {
    condition     = alltrue([for s in var.publish_subjects : startswith(s, "repo:") && !strcontains(s, "*")])
    error_message = "Only exact repository subjects are accepted."
  }
}
variable "infra_subjects" {
  type    = list(string)
  default = []
  validation {
    condition     = alltrue([for s in var.infra_subjects : startswith(s, "repo:") && !strcontains(s, "*")])
    error_message = "Only exact repository/environment subjects are accepted."
  }
}
variable "infra_policy_arn" {
  type    = string
  default = null
}

variable "start_service" {
  type    = bool
  default = false
}

variable "promotion_source_arn" {
  type    = string
  default = null
}

# Supplied after the actual backend defines its migration executable.
variable "migration_command" {
  type    = list(string)
  default = []
}
variable "migration_entrypoint" {
  type    = list(string)
  default = []
}
variable "migration_environment" {
  type    = map(string)
  default = {}
}


variable "expected_account_id" {
  description = "AWS account confirmed with STS before planning; prevents deployment to another account."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "Provide the real 12-digit AWS account ID confirmed by aws sts get-caller-identity."
  }
}
variable "owner" {
  description = "Owner tag from the reference account convention."
  type        = string
  default     = "Alunos"
  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "Owner cannot be empty."
  }
}
variable "tag_environment" {
  description = "AWS Environment tag accepted by the account policy; logical environment remains develop/production."
  type        = string
  default     = null
  validation {
    condition     = var.tag_environment == null ? true : length(trimspace(var.tag_environment)) > 0
    error_message = "Provide a nonempty Environment tag or null to use the logical environment."
  }
}
variable "additional_tags" {
  description = "Additional account tags; standard project/account tags keep their dedicated values."
  type        = map(string)
  default     = {}
}

variable "enable_notifications" {
  description = "Enable after SNS permissions and a recipient are configured."
  type        = bool
  default     = false
}

variable "availability_mode" {
  description = "MVP uses a single task and Single-AZ RDS; ha enforces redundancy and alerts."
  type        = string
  default     = "mvp"
  validation {
    condition     = contains(["mvp", "ha"], var.availability_mode)
    error_message = "Use mvp or ha."
  }
}
variable "database_initialization" {
  type    = string
  default = "startup"
  validation {
    condition     = contains(["migration", "startup"], var.database_initialization)
    error_message = "Use migration or startup."
  }
}
variable "database_bootstrap_image_digest" {
  type    = string
  default = null
  validation {
    condition     = var.database_bootstrap_image_digest == null ? true : can(regex("^sha256:[0-9a-f]{64}$", var.database_bootstrap_image_digest))
    error_message = "Use an immutable image digest."
  }
}

variable "network_state_bucket" { type = string }
variable "network_state_key" {
  type    = string
  default = "shared-network/terraform.tfstate"
}
variable "force_delete_images" {
  type    = bool
  default = false
}

variable "frontend_origin" {
  type    = string
  default = "http://localhost:4200"
}
