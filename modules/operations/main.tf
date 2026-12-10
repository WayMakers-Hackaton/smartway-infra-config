variable "enable_notifications" {
  type    = bool
  default = true
}
variable "enable_budget" {
  type    = bool
  default = true
}
variable "name" {
  type = string
}
variable "email" {
  type = string
}
variable "budget_usd" {
  type = number
}
variable "app" {

  type    = object({ cluster = string, service = string, alb_suffix = string, target_suffix = string })
  default = null
}
variable "environment" {
  type = string
}
variable "db_id" {
  type = string
}
resource "aws_sns_topic" "alerts" {
  count = var.enable_notifications ? 1 : 0
  name  = "${var.name}-alerts"
}
resource "aws_sns_topic_subscription" "email" {

  count     = var.enable_notifications && var.email != null ? 1 : 0
  topic_arn = aws_sns_topic.alerts[0].arn
  protocol  = "email"
  endpoint  = var.email
}
locals {
  notification_actions = var.enable_notifications ? [aws_sns_topic.alerts[0].arn] : []

  metrics = var.app == null ? {} : {
    healthy = { namespace = "AWS/ApplicationELB", metric = "HealthyHostCount", stat = "Minimum", op = "LessThanThreshold", threshold = 1, missing = "breaching", dimensions = { LoadBalancer = var.app.alb_suffix, TargetGroup = var.app.target_suffix } },
    api5xx  = { namespace = "AWS/ApplicationELB", metric = "HTTPCode_Target_5XX_Count", stat = "Sum", op = "GreaterThanOrEqualToThreshold", threshold = 5, missing = "notBreaching", dimensions = { LoadBalancer = var.app.alb_suffix } },
    alb5xx  = { namespace = "AWS/ApplicationELB", metric = "HTTPCode_ELB_5XX_Count", stat = "Sum", op = "GreaterThanOrEqualToThreshold", threshold = 5, missing = "notBreaching", dimensions = { LoadBalancer = var.app.alb_suffix } },
    cpu     = { namespace = "AWS/ECS", metric = "CPUUtilization", stat = "Average", op = "GreaterThanThreshold", threshold = 80, missing = "missing", dimensions = { ClusterName = var.app.cluster, ServiceName = var.app.service } },
    memory = { namespace = "AWS/ECS", metric = "MemoryUtilization", stat = "Average", op = "GreaterThanThreshold", threshold = 80, missing = "missing", dimensions = { ClusterName = var.app.cluster, ServiceName = var.app.service
      }

    }


  }
}
resource "aws_cloudwatch_metric_alarm" "app" {

  for_each            = local.metrics
  alarm_name          = "${var.name}-${each.key}"
  namespace           = each.value.namespace
  metric_name         = each.value.metric
  statistic           = each.value.stat
  comparison_operator = each.value.op
  threshold           = each.value.threshold
  treat_missing_data  = each.value.missing
  dimensions          = each.value.dimensions
  period              = 60
  evaluation_periods  = 3
  alarm_actions       = local.notification_actions
  ok_actions          = local.notification_actions
}
resource "aws_cloudwatch_metric_alarm" "db_storage" {

  alarm_name          = "${var.name}-db-free-storage"
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  statistic           = "Minimum"
  comparison_operator = "LessThanThreshold"
  threshold           = 5368709120
  period              = 300
  evaluation_periods  = 2
  dimensions = { DBInstanceIdentifier = var.db_id

  }
  alarm_actions = local.notification_actions
}
resource "aws_budgets_budget" "this" {
  count = var.enable_budget ? 1 : 0

  name         = var.name
  budget_type  = "COST"
  limit_amount = tostring(var.budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"
  cost_filter {
    name   = "TagKeyValue"
    values = [join("$", ["user:SmartWayEnvironment", var.environment])]

  }
  dynamic "notification" {

    for_each = var.email == null ? [] : [80, 100]
    content {

      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.email]


    }


  }
}

moved {
  from = aws_budgets_budget.this
  to   = aws_budgets_budget.this[0]
}

moved {
  from = aws_sns_topic.alerts
  to   = aws_sns_topic.alerts[0]
}
