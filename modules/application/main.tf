variable "name" {
  type = string
}
variable "region" {
  type = string
}
variable "vpc_id" {
  type = string
}
variable "public_subnets" {
  type = list(string)
}
variable "private_subnets" {
  type = list(string)
}
variable "alb_sg" {
  type = string
}
variable "app_sg" {
  type = string
}
variable "repository_arn" {
  type = string
}
variable "image" {
  type = string
}
variable "certificate_arn" {
  type = string
}
variable "db_host" {
  type = string
}
variable "master_secret" {
  type = string
}
variable "app_secret" {
  type = string
}
variable "cpu" {
  type = number
}
variable "memory" {
  type = number
}
variable "start_service" {
  type = bool
}
variable "desired_count" {
  type = number
}
variable "max_count" {
  type = number
}
variable "log_retention" {
  type = number
}
variable "deletion_protection" {
  type = bool
}
resource "aws_cloudwatch_log_group" "this" {

  name              = "/smartway/${var.name}"
  retention_in_days = var.log_retention
}
locals {

  assume = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "ecs-tasks.amazonaws.com" }, Action = "sts:AssumeRole" }] })
  environment = [
    { name = "SPRING_PROFILES_ACTIVE", value = "cloud" },
    { name = "SPRING_SERVLET_ENCODING_CHARSET", value = "UTF-8" },
    { name = "SPRING_SERVLET_ENCODING_FORCE_RESPONSE", value = "true" },
    { name = "SMARTWAY_FRONTEND_ORIGIN", value = var.frontend_origin },
    { name = "SPRING_DATASOURCE_URL", value = "jdbc:postgresql://${var.db_host}:5432/smartway?sslmode=verify-full&sslrootcert=/app/rds-ca.pem"

    }
  ]
  logs = { logDriver = "awslogs", options = { awslogs-group = aws_cloudwatch_log_group.this.name, awslogs-region = var.region, awslogs-stream-prefix = "ecs"
    }

  }
}
resource "aws_iam_role" "execution" {

  for_each           = toset(["api", "migration"])
  name               = "${var.name}-${each.key}-execution"
  assume_role_policy = local.assume
}
resource "aws_iam_role_policy" "execution" {

  for_each = aws_iam_role.execution
  role     = each.value.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*" },
    { Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage"], Resource = var.repository_arn },
    { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${aws_cloudwatch_log_group.this.arn}:*" },
    { Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = each.key == "api" ? [var.app_secret] : [var.app_secret, var.master_secret]

    }
  ] })
}
resource "aws_iam_role" "task" {

  name               = "${var.name}-application"
  assume_role_policy = local.assume
  # The application has no AWS API permissions.
}
resource "aws_ecs_cluster" "this" {

  name = var.name
  setting {
    name  = "containerInsights"
    value = "enabled"

  }
}
resource "aws_ecs_task_definition" "api" {

  # Retain previous revisions for rollback without account-wide deregistration rights.
  skip_destroy             = true
  family                   = "${var.name}-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = tostring(var.cpu)
  memory                   = tostring(var.memory)
  execution_role_arn       = aws_iam_role.execution["api"].arn
  task_role_arn            = aws_iam_role.task.arn
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"

  }
  container_definitions = replace(jsonencode([{
    name                   = "api", image = var.image, essential = true,
    readonlyRootFilesystem = true,
    portMappings           = [{ containerPort = 8080, hostPort = 8080, protocol = "tcp" }],
    environment            = concat(local.environment, [{ name = "SPRING_DATASOURCE_USERNAME", value = "smartway_app" }, { name = "SPRING_FLYWAY_ENABLED", value = "false" }]),
    secrets                = [{ name = "SPRING_DATASOURCE_PASSWORD", valueFrom = "${var.app_secret}:password::" }],
    logConfiguration       = local.logs,
    healthCheck            = { command = ["CMD-SHELL", "curl -fsS http://localhost:8080/actuator/health/readiness || exit 1"], interval = 30, timeout = 5, retries = 3, startPeriod = 120 },
    mountPoints            = [{ sourceVolume = "tmp", containerPath = "/app/tmp", readOnly = false }],
    linuxParameters        = { initProcessEnabled = true, capabilities = { add = [], drop = ["ALL"] } }, stopTimeout = 60,
    systemControls         = [], volumesFrom = []
  }]), "\\u0026", "&")
  volume {
    name                = "tmp"
    configure_at_launch = false

  }
  lifecycle {
    create_before_destroy = true
  }
}
resource "aws_ecs_task_definition" "migration" {
  count = var.database_initialization == "migration" ? 1 : 0

  family                   = "${var.name}-migration"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = tostring(var.cpu)
  memory                   = tostring(var.memory)
  execution_role_arn       = aws_iam_role.execution["migration"].arn
  task_role_arn            = aws_iam_role.task.arn
  container_definitions = jsonencode([{
    name       = "migration", image = var.image, essential = true,
    entryPoint = var.migration_entrypoint,
    command    = var.migration_command,
    environment = concat(local.environment, [
      { name = "SPRING_DATASOURCE_USERNAME", value = "smartway_owner" }
    ], [for key, value in var.migration_environment : { name = key, value = value }]),
    secrets          = [{ name = "SPRING_DATASOURCE_PASSWORD", valueFrom = "${var.master_secret}:password::" }, { name = "APP_DB_PASSWORD", valueFrom = "${var.app_secret}:password::" }],
    logConfiguration = local.logs
  }])
}
resource "aws_lb" "this" {

  name                       = var.name
  load_balancer_type         = "application"
  internal                   = false
  security_groups            = [var.alb_sg]
  subnets                    = var.public_subnets
  enable_deletion_protection = var.deletion_protection
  drop_invalid_header_fields = true
}
resource "aws_lb_target_group" "this" {

  name_prefix          = "sw-"
  port                 = 8080
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = var.vpc_id
  deregistration_delay = 60
  health_check {
    path                = "/actuator/health/readiness"
    matcher             = "200"
    interval            = 30
    healthy_threshold   = 2
    unhealthy_threshold = 3

  }
  lifecycle {
    create_before_destroy = true

  }
}
resource "aws_lb_listener" "https" {

  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn

  }
}
resource "aws_ecs_service" "this" {

  name                               = var.name
  cluster                            = aws_ecs_cluster.this.id
  task_definition                    = aws_ecs_task_definition.api.arn
  desired_count                      = var.start_service ? var.desired_count : 0
  launch_type                        = "FARGATE"
  platform_version                   = "1.4.0"
  health_check_grace_period_seconds  = 180
  deployment_minimum_healthy_percent = var.database_initialization == "startup" ? 0 : 100
  deployment_maximum_percent         = var.database_initialization == "startup" ? 100 : 200
  availability_zone_rebalancing      = var.database_initialization == "startup" ? "DISABLED" : "ENABLED"
  wait_for_steady_state              = true
  deployment_circuit_breaker {
    enable   = true
    rollback = true

  }
  network_configuration {

    subnets          = var.private_subnets
    security_groups  = [var.app_sg]
    assign_public_ip = false


  }
  load_balancer {
    target_group_arn = aws_lb_target_group.this.arn
    container_name   = "api"
    container_port   = 8080

  }
  depends_on = [aws_lb_listener.https, aws_iam_role_policy.execution]
  # Only autoscaling owns desired_count. Terraform owns task_definition and image.
  lifecycle {
    ignore_changes = [desired_count]

  }
}
resource "aws_appautoscaling_target" "this" {

  min_capacity       = var.start_service ? var.desired_count : 0
  max_capacity       = var.start_service ? var.max_count : 0
  resource_id        = "service/${aws_ecs_cluster.this.name}/${aws_ecs_service.this.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"
}
resource "aws_appautoscaling_policy" "cpu" {

  name               = "${var.name}-cpu"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.this.resource_id
  scalable_dimension = aws_appautoscaling_target.this.scalable_dimension
  service_namespace  = "ecs"
  target_tracking_scaling_policy_configuration {

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"

    }
    target_value       = 60
    scale_in_cooldown  = 300
    scale_out_cooldown = 60


  }
}
output "autoscaling_min" { value = aws_appautoscaling_target.this.min_capacity }
output "autoscaling_max" { value = aws_appautoscaling_target.this.max_capacity }
output "availability_zone_rebalancing" { value = aws_ecs_service.this.availability_zone_rebalancing }
output "cluster" {
  value = aws_ecs_cluster.this.name
}
output "service" {
  value = aws_ecs_service.this.name
}
output "alb_dns" {
  value = aws_lb.this.dns_name
}
output "alb_arn" {
  value = aws_lb.this.arn
}
output "alb_zone" {
  value = aws_lb.this.zone_id
}
output "alb_suffix" {
  value = aws_lb.this.arn_suffix
}
output "target_suffix" {
  value = aws_lb_target_group.this.arn_suffix
}
output "migration_task" {
  value = try(aws_ecs_task_definition.migration[0].arn, null)
}
output "pass_roles" {
  value = [aws_iam_role.execution["migration"].arn, aws_iam_role.task.arn]
}

output "api_task" {
  value = aws_ecs_task_definition.api.arn
}

variable "migration_command" {
  type = list(string)
}
variable "migration_entrypoint" {
  type = list(string)
}
variable "migration_environment" {
  type = map(string)
}

variable "database_initialization" {
  type    = string
  default = "migration"
  validation {
    condition     = contains(["migration", "startup"], var.database_initialization)
    error_message = "Use migration or startup."
  }
}
variable "frontend_origin" {
  type    = string
  default = "http://localhost:4200"
}
variable "database_bootstrap_image" {
  type    = string
  default = null
}
resource "aws_ecs_task_definition" "database_bootstrap" {
  count                    = var.database_initialization == "startup" ? 1 : 0
  family                   = "${var.name}-database-bootstrap"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.execution["migration"].arn
  task_role_arn            = aws_iam_role.task.arn
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }
  container_definitions = jsonencode([{
    mountPoints            = []
    portMappings           = []
    systemControls         = []
    volumesFrom            = []
    name                   = "database-bootstrap"
    image                  = var.database_bootstrap_image
    essential              = true
    readonlyRootFilesystem = true
    environment = [
      { name = "PGHOST", value = var.db_host },
      { name = "PGPORT", value = "5432" },
      { name = "PGDATABASE", value = "smartway" },
      { name = "PGUSER", value = "smartway_owner" },
      { name = "PGSSLMODE", value = "verify-full" },
      { name = "PGSSLROOTCERT", value = "/rds-ca.pem" },
      { name = "PGAPPNAME", value = "smartway-database-bootstrap" }
    ]
    secrets = [
      { name = "PGPASSWORD", valueFrom = "${var.master_secret}:password::" },
      { name = "APP_DB_PASSWORD", valueFrom = "${var.app_secret}:password::" }
    ]
    logConfiguration = local.logs
    linuxParameters  = { initProcessEnabled = true, capabilities = { add = [], drop = ["ALL"] } }
  }])
}
output "database_bootstrap_task" {
  value = try(aws_ecs_task_definition.database_bootstrap[0].arn, null)
}
