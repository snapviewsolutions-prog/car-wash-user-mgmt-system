# P1.4 — Post-confirmation Lambda hook (skeleton)
#
# Deploy a Node.js handler that POSTs to:
#   ${var.provision_api_base_url}/api/v1/auth/internal/provision-user
# with header `X-Provisioning-Secret`.
#
# Wire the function ARN to `aws_cognito_user_pool.primary` lambda_config when ready.

variable "provision_api_base_url" {
  type        = string
  description = "HTTPS base URL for Cognito post-confirmation provisioning webhook"
  default     = ""
}

output "cognito_post_confirm_hook_status" {
  value = var.provision_api_base_url != "" ? "configure-lambda-manually" : "not-configured"
}
