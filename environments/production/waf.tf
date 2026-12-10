variable "enable_waf" {
  description = "Rate and body-size protection for the public MVP API."
  type        = bool
  default     = true
}

resource "aws_wafv2_web_acl" "api" {
  count = var.enable_application && var.enable_waf ? 1 : 0
  name  = "${local.name}-api"
  scope = "REGIONAL"
  default_action {
    allow {}
  }
  rule {
    name     = "rate-per-client"
    priority = 0
    action {
      block {}
    }
    statement {
      rate_based_statement {
        limit              = 600
        aggregate_key_type = "IP"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${local.name}-rate"
      sampled_requests_enabled   = false
    }
  }
  rule {
    name     = "maximum-request-body"
    priority = 1
    action {
      block {}
    }
    statement {
      size_constraint_statement {
        comparison_operator = "GT"
        size                = 8192
        field_to_match {
          body {
            oversize_handling = "MATCH"
          }
        }
        text_transformation {
          priority = 0
          type     = "NONE"
        }
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${local.name}-body"
      sampled_requests_enabled   = false
    }
  }
  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${local.name}-api"
    sampled_requests_enabled   = false
  }
}

resource "aws_wafv2_web_acl_association" "api" {
  count        = var.enable_application && var.enable_waf ? 1 : 0
  resource_arn = module.application[0].alb_arn
  web_acl_arn  = aws_wafv2_web_acl.api[0].arn
}
