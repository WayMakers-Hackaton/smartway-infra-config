variable "name" {
  type = string
}
variable "subnets" {
  type = list(string)
}
variable "sg" {
  type = string
}
variable "multi_az" {
  type = bool
}
variable "instance_class" {
  type = string
}
variable "retention" {
  type = number
}
variable "deletion_protection" {
  type = bool
}
variable "skip_final_snapshot" {
  type = bool
}
variable "final_snapshot_identifier" {
  type = string
}
variable "engine_version" {
  type = string
}
resource "aws_db_subnet_group" "this" {

  name       = var.name
  subnet_ids = var.subnets
}
resource "aws_db_instance" "this" {

  identifier                  = var.name
  engine                      = "postgres"
  engine_version              = var.engine_version
  instance_class              = var.instance_class
  allocated_storage           = 20
  max_allocated_storage       = 100
  storage_type                = "gp3"
  storage_encrypted           = true
  db_name                     = "smartway"
  username                    = "smartway_owner"
  manage_master_user_password = true
  db_subnet_group_name        = aws_db_subnet_group.this.name
  vpc_security_group_ids      = [var.sg]
  publicly_accessible         = false
  multi_az                    = var.multi_az
  backup_retention_period     = var.retention
  backup_window               = "03:00-04:00"
  maintenance_window          = "sun:04:00-sun:05:00"
  deletion_protection         = var.deletion_protection
  skip_final_snapshot         = var.skip_final_snapshot
  final_snapshot_identifier   = var.skip_final_snapshot ? null : var.final_snapshot_identifier
  auto_minor_version_upgrade  = true
  copy_tags_to_snapshot       = true
  apply_immediately           = false
}
resource "aws_secretsmanager_secret" "app" {

  name                    = "${var.name}/app-database"
  recovery_window_in_days = 30
  description             = "Application password JSON; version provisioned outside Terraform"
}
output "address" {
  value = aws_db_instance.this.address
}
output "id" {
  value = aws_db_instance.this.id
}
output "master_secret" {
  value = aws_db_instance.this.master_user_secret[0].secret_arn
}
output "app_secret" {
  value = aws_secretsmanager_secret.app.arn
}

output "identifier" {
  value = aws_db_instance.this.identifier
}
