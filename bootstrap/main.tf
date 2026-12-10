provider "aws" {
  region              = var.region
  allowed_account_ids = [var.expected_account_id]
  default_tags {
    tags = merge(var.additional_tags, {
      Owner               = var.owner
      ManagedBy           = "Terraform"
      Project             = "SmartWay"
      Environment         = coalesce(var.tag_environment, "dev")
      SmartWayEnvironment = "shared"
    })
  }
}
variable "region" {

  type = string
}
variable "state_bucket" {

  type = string
}
resource "aws_s3_bucket" "state" {


  bucket        = var.state_bucket
  force_destroy = false
  lifecycle {

    prevent_destroy = true

  }
  tags = { Name = var.state_bucket, Purpose = "TerraformState"

  }
}
resource "aws_s3_bucket_versioning" "state" {


  bucket = aws_s3_bucket.state.id
  versioning_configuration {

    status = "Enabled"

  }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {


  bucket = aws_s3_bucket.state.id
  rule {
    blocked_encryption_types = ["SSE-C"]


    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }

  }
}
resource "aws_s3_bucket_public_access_block" "state" {


  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_policy" "tls" {


  bucket = aws_s3_bucket.state.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Sid      = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = "s3:*",
    Resource = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"],
    Condition = { Bool = { "aws:SecureTransport" = "false"
      }

    }
  }] })
}
resource "aws_s3_bucket_lifecycle_configuration" "plans" {


  bucket = aws_s3_bucket.state.id
  rule {


    id     = "expire-reviewed-plans"
    status = "Enabled"
    filter {

      prefix = "plans/"

    }
    expiration {

      days = 7

    }
    noncurrent_version_expiration {

      noncurrent_days = 7

    }


  }
}
output "bucket" {

  value = aws_s3_bucket.state.id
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
