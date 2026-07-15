variable "bucket_name" {
  type = string
}

variable "ia_transition_days" {
  description = "Days before transitioning objects to Standard-IA"
  type        = number
  default     = 30
}

variable "glacier_transition_days" {
  description = "Days before transitioning objects to Glacier"
  type        = number
  default     = 90
}

variable "expiration_days" {
  description = "Days before objects are expired/deleted. Set to 0 to disable expiration."
  type        = number
  default     = 0
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = var.bucket_name

  rule {
    id     = "tiered-storage-lifecycle"
    status = "Enabled"

    transition {
      days          = var.ia_transition_days
      storage_class = "STANDARD_IA"
    }

    transition {
      days          = var.glacier_transition_days
      storage_class = "GLACIER"
    }

    dynamic "expiration" {
      for_each = var.expiration_days > 0 ? [1] : []
      content {
        days = var.expiration_days
      }
    }

    noncurrent_version_transition {
      noncurrent_days = var.ia_transition_days
      storage_class   = "STANDARD_IA"
    }

    noncurrent_version_expiration {
      noncurrent_days = var.glacier_transition_days
    }
  }
}
