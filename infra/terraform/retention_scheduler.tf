# P8.3 — EventBridge schedule skeleton (enable with retention_schedule_enabled = true)
#
# Ops: point a Lambda or API Destination at:
#   POST ${var.retention_api_base}/api/v1/retention/reconcile
#   Header: X-Retention-Scheduler-Secret: <RETENTION_SCHEDULER_SECRET>

variable "retention_schedule_enabled" {
  type        = bool
  description = "Create nightly CloudWatch Events rule (wire target in ops)"
  default     = false
}

variable "retention_api_base" {
  type        = string
  description = "API base URL without trailing slash, e.g. https://api.staging.example.com"
  default     = ""
}

resource "aws_cloudwatch_event_rule" "retention_nightly" {
  count               = var.retention_schedule_enabled ? 1 : 0
  name                = "carwash-retention-nightly"
  description         = "03:00 UTC — invoke retention reconcile (attach HTTP/Lambda target in ops)"
  schedule_expression = "cron(0 3 * * ? *)"
}

output "retention_reconcile_url" {
  value = var.retention_api_base != "" ? "${var.retention_api_base}/api/v1/retention/reconcile" : "not-configured"
}

output "retention_schedule_rule_arn" {
  value = var.retention_schedule_enabled ? aws_cloudwatch_event_rule.retention_nightly[0].arn : null
}
