# Image retention on the Dart stack runs on the API host (cron), not via HTTP:
#
#   0 3 * * 0 cd /opt/carwash/apps/api_server && dart run bin/retention_purge.dart
#
# See apps/api_server/README.md. This rule is optional if you wire SSM/cron on the VM.

variable "retention_schedule_enabled" {
  type        = bool
  description = "Create nightly EventBridge rule (wire SSM/cron target on API VM in ops)"
  default     = false
}

resource "aws_cloudwatch_event_rule" "retention_nightly" {
  count               = var.retention_schedule_enabled ? 1 : 0
  name                = "carwash-retention-nightly"
  description         = "03:00 UTC — trigger image retention on API host (Dart retention_purge.dart)"
  schedule_expression = "cron(0 3 * * ? *)"
}

output "retention_schedule_rule_arn" {
  value = var.retention_schedule_enabled ? aws_cloudwatch_event_rule.retention_nightly[0].arn : null
}
