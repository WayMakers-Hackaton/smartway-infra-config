variable "name" {
  type = string
}
resource "aws_ecr_repository" "this" {

  name                 = var.name
  image_tag_mutability = "IMMUTABLE"
  force_delete         = var.force_delete
  image_scanning_configuration {
    scan_on_push = true

  }
  encryption_configuration {
    encryption_type = "AES256"

  }
}
resource "aws_ecr_lifecycle_policy" "this" {

  repository = aws_ecr_repository.this.name
  policy = jsonencode({ rules = [{ rulePriority = 1, description = "Expire untagged images after 14 days",
    selection = { tagStatus = "untagged", countType = "sinceImagePushed", countUnit = "days", countNumber = 14 },
  action = { type = "expire" } }] })
}
output "url" {
  value = aws_ecr_repository.this.repository_url
}
output "arn" {
  value = aws_ecr_repository.this.arn
}

variable "force_delete" {
  type    = bool
  default = false
}
