# Glue catalog for Athena analytics over S3 JSONL exports.
# Apply after analytics bucket exists and at least one export has run.

variable "athena_database_name" {
  type        = string
  description = "Glue/Athena database for carwash analytics"
  default     = "carwash_analytics"
}

variable "athena_jobs_table_name" {
  type        = string
  default     = "carwash_jobs"
}

resource "aws_glue_catalog_database" "analytics" {
  count = var.s3_analytics_bucket_name != "" ? 1 : 0
  name  = var.athena_database_name
}

resource "aws_glue_catalog_table" "carwash_jobs" {
  count         = var.s3_analytics_bucket_name != "" ? 1 : 0
  name          = var.athena_jobs_table_name
  database_name = aws_glue_catalog_database.analytics[0].name

  table_type = "EXTERNAL_TABLE"

  parameters = {
    classification  = "json"
    compressionType = "gzip"
  }

  storage_descriptor {
    location      = "s3://${var.s3_analytics_bucket_name}/${var.s3_analytics_prefix}/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"

    ser_de_info {
      serialization_library = "org.openx.data.jsonserde.JsonSerDe"
    }

    columns {
      name = "job_id"
      type = "string"
    }
    columns {
      name = "enterprise_id"
      type = "string"
    }
    columns {
      name = "center_id"
      type = "string"
    }
    columns {
      name = "bay_id"
      type = "string"
    }
    columns {
      name = "vehicle_id"
      type = "string"
    }
    columns {
      name = "vehicle_type"
      type = "string"
    }
    columns {
      name = "job_type"
      type = "string"
    }
    columns {
      name = "status"
      type = "string"
    }
    columns {
      name = "price"
      type = "double"
    }
    columns {
      name = "amount_paid"
      type = "double"
    }
    columns {
      name = "refunded_amount"
      type = "double"
    }
    columns {
      name = "patron_id"
      type = "string"
    }
    columns {
      name = "created_at"
      type = "string"
    }
    columns {
      name = "started_at"
      type = "string"
    }
    columns {
      name = "completed_at"
      type = "string"
    }
    columns {
      name = "expected_delivery_at"
      type = "string"
    }
  }

  partition_keys {
    name = "scope_id"
    type = "string"
  }
  partition_keys {
    name = "dt"
    type = "string"
  }
}

variable "s3_analytics_prefix" {
  type    = string
  default = "analytics"
}

output "athena_database" {
  value = try(aws_glue_catalog_database.analytics[0].name, null)
}

output "athena_jobs_table" {
  value = try(aws_glue_catalog_table.carwash_jobs[0].name, null)
}
