variable "region" { type = string }
variable "network_name" {
  description = "Physical network prefix. Preserve the existing prefix when adopting a live VPC."
  type        = string
  default     = "smartway-shared"
}
variable "expected_account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "Provide the AWS account verified by STS."
  }
}
variable "owner" {
  type    = string
  default = "Alunos"
}
variable "tag_environment" {
  type    = string
  default = "dev"
}
variable "cidr" {
  type    = string
  default = "10.42.0.0/16"
}
variable "azs" {
  type = list(string)
  validation {
    condition     = length(var.azs) == 2 && length(distinct(var.azs)) == 2
    error_message = "Provide two distinct AZs."
  }
}
variable "endpoint_az_count" {
  type    = number
  default = 1
}
