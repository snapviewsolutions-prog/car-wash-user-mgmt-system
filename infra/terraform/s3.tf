# Phase 2 — org bucket + customer prefix model (2b)
# Keys: `{optional_prefix}/customer_id={id}/outletId/washId/...`

variable "s3_bucket_name" {
  type        = string
  description = "Shared media bucket for all tenants"
  default     = ""
}

resource "aws_s3_bucket" "media" {
  count  = var.s3_bucket_name != "" ? 1 : 0
  bucket = var.s3_bucket_name

  tags = {
    Name        = "${var.name_prefix}-media"
    ManagedBy   = "carwash-terraform"
    TenancyMode = "prefix-customer_id"
  }
}

resource "aws_s3_bucket_public_access_block" "media" {
  count  = length(aws_s3_bucket.media)
  bucket = aws_s3_bucket.media[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "media" {
  count  = length(aws_s3_bucket.media)
  bucket = aws_s3_bucket.media[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

output "s3_media_bucket" {
  value = try(aws_s3_bucket.media[0].id, null)
}
