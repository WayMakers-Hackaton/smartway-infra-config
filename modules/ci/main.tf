variable "name" {
  type = string
}
variable "oidc_provider_arn" {
  type = string
}
variable "publish_subjects" {
  type = list(string)
}
variable "infra_subjects" {
  type = list(string)
}
variable "infra_policy_arn" {
  type = string
}
variable "repository_arn" {
  type = string
}
locals {
  subjects = { publish = var.publish_subjects, infra = var.infra_subjects
  }
}
resource "aws_iam_role" "ci" {

  for_each = local.subjects
  name     = "${var.name}-ci-${each.key}"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Principal = { Federated = var.oidc_provider_arn }, Action = "sts:AssumeRoleWithWebIdentity",
    Condition = { StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com", "token.actions.githubusercontent.com:sub" = each.value
      }

    }
  }] })
}
resource "aws_iam_role_policy" "publish" {

  role = aws_iam_role.ci["publish"].id
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*" },
    { Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:DescribeImages"], Resource = var.repository_arn

    }
  ] })
}
resource "aws_iam_role_policy_attachment" "infra" {

  role       = aws_iam_role.ci["infra"].name
  policy_arn = var.infra_policy_arn
}
output "publish_role" {
  value = aws_iam_role.ci["publish"].arn
}
output "infra_role" {
  value = aws_iam_role.ci["infra"].arn
}

variable "promotion_source_arn" {
  type    = string
  default = null
}
resource "aws_iam_role_policy" "promotion" {
  count  = var.promotion_source_arn == null ? 0 : 1
  role   = aws_iam_role.ci["publish"].id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = ["ecr:BatchGetImage", "ecr:DescribeImages", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"], Resource = var.promotion_source_arn }] })
}
