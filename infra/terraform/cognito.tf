terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

variable "aws_region" {
  description = "Region for Cognito"
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  type        = string
  default     = "carwash-staging"
}

# -----------------------------------------------------------------------------
# P1.1 Cognito User Pool — mobile-ready (PASSWORD + SRP)
# P1.2 Groups map to Role strings in shared package
# JWT/API claims use the "custom:" prefix (e.g. custom:tenant_id); schema names omit it.
# -----------------------------------------------------------------------------

resource "aws_cognito_user_pool" "primary" {
  name = "${var.name_prefix}-users"

  auto_verified_attributes = ["email"]
  username_attributes      = ["email"]

  schema {
    name                = "email"
    attribute_data_type = "String"
    required            = true
    mutable             = false
  }

  # Custom attribute names: max 20 chars; omit "custom:" — Cognito/Terraform add the prefix.
  schema {
    name                     = "tenant_id"
    attribute_data_type      = "String"
    developer_only_attribute = false
    mutable                  = true
    string_attribute_constraints {
      min_length = 1
      max_length = 64
    }
  }

  schema {
    name                     = "organization_id"
    attribute_data_type      = "String"
    developer_only_attribute = false
    mutable                  = true
    string_attribute_constraints {
      min_length = 1
      max_length = 64
    }
  }

  schema {
    name                     = "outlet_id"
    attribute_data_type      = "String"
    developer_only_attribute = false
    mutable                  = true
    string_attribute_constraints {
      min_length = 1
      max_length = 64
    }
  }

  schema {
    name                     = "customer_id"
    attribute_data_type      = "String"
    developer_only_attribute = false
    mutable                  = true
    string_attribute_constraints {
      min_length = 1
      max_length = 64
    }
  }

  password_policy {
    minimum_length                   = 10
    temporary_password_validity_days = 7
    require_lowercase                = true
    require_numbers                  = true
    require_symbols                  = false
    require_uppercase                = true
  }
}

locals {
  role_groups = [
    "SUPER_ADMIN",
    "ORG_ADMIN",
    "REGIONAL_MANAGER",
    "OUTLET_MANAGER",
    "SUPERVISOR",
    "SERVICE_AGENT",
    "READ_ONLY_AUDITOR",
  ]
}

resource "aws_cognito_user_group" "role" {
  for_each     = toset(local.role_groups)
  name         = each.key
  user_pool_id = aws_cognito_user_pool.primary.id
  description  = "RBAC parity with @carwash/shared Role (${each.key})"
}

resource "aws_cognito_user_pool_client" "mobile" {
  name         = "${var.name_prefix}-mobile"
  user_pool_id = aws_cognito_user_pool.primary.id

  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]

  access_token_validity  = 60
  id_token_validity      = 60
  refresh_token_validity = 30
  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }

  generate_secret                                = false
  prevent_user_existence_errors                  = "ENABLED"
  enable_token_revocation                        = true
  enable_propagate_additional_user_context_data  = false
}

resource "aws_cognito_user_pool_client" "web" {
  name         = "${var.name_prefix}-web"
  user_pool_id = aws_cognito_user_pool.primary.id

  explicit_auth_flows = [
    "ALLOW_USER_PASSWORD_AUTH",
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]

  access_token_validity  = 60
  id_token_validity      = 60
  refresh_token_validity = 30
  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }

  generate_secret                                = false
  prevent_user_existence_errors                  = "ENABLED"
  enable_token_revocation                        = true
  enable_propagate_additional_user_context_data  = false
}

output "cognito_user_pool_id" {
  value = aws_cognito_user_pool.primary.id
}

output "cognito_mobile_client_id" {
  value = aws_cognito_user_pool_client.mobile.id
}

output "cognito_web_client_id" {
  value = aws_cognito_user_pool_client.web.id
}

output "issuer_url" {
  value = "https://cognito-idp.${var.aws_region}.amazonaws.com/${aws_cognito_user_pool.primary.id}"
}
