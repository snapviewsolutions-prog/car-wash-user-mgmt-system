variable "aws_region" {
  description = "AWS region (must match Cognito/S3 from infra/terraform)"
  type        = string
}

variable "name_prefix" {
  description = "Resource name prefix, e.g. carwash-prod"
  type        = string
}

variable "s3_bucket_name" {
  description = "Wash media bucket (from infra/terraform output s3_media_bucket)"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type (t4g.micro recommended for cost)"
  type        = string
  default     = "t4g.micro"
}

variable "ssh_key_name" {
  description = "Optional EC2 key pair for SSH. Prefer SSM Session Manager when empty."
  type        = string
  default     = ""
}

variable "admin_ssh_cidr" {
  description = "CIDR allowed to SSH on port 22. Leave empty to disable SSH ingress."
  type        = string
  default     = ""
}

variable "root_volume_gb" {
  description = "Root EBS volume size (GB)"
  type        = number
  default     = 20
}

variable "enable_elastic_ip" {
  description = "Attach a Elastic IP (optional; not required for Cloudflare Tunnel)"
  type        = bool
  default     = false
}

variable "api_secret_name" {
  description = "Secrets Manager secret name/ARN for API .env JSON. Defaults to <name_prefix>/prod/api"
  type        = string
  default     = ""
}
