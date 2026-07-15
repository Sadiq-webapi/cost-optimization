variable "cur_bucket_name" {
  description = "S3 bucket name to receive the Cost & Usage Report"
  type        = string
}

variable "report_name" {
  type    = string
  default = "cost-and-usage-report"
}

resource "aws_s3_bucket" "cur" {
  bucket = var.cur_bucket_name

  tags = {
    Purpose = "cost-usage-report"
  }
}

resource "aws_s3_bucket_public_access_block" "cur" {
  bucket                  = aws_s3_bucket.cur.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "cur" {
  bucket = aws_s3_bucket.cur.id

  rule {
    id     = "expire-old-cur-data"
    status = "Enabled"

    transition {
      days          = 90
      storage_class = "STANDARD_IA"
    }

    expiration {
      days = 730
    }
  }
}

resource "aws_s3_bucket_policy" "cur_delivery" {
  bucket = aws_s3_bucket.cur.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowBillingReportsDelivery"
        Effect = "Allow"
        Principal = {
          Service = "billingreports.amazonaws.com"
        }
        Action   = ["s3:GetBucketAcl", "s3:GetBucketPolicy"]
        Resource = aws_s3_bucket.cur.arn
      },
      {
        Sid    = "AllowBillingReportsPut"
        Effect = "Allow"
        Principal = {
          Service = "billingreports.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.cur.arn}/*"
      }
    ]
  })
}

# Cost & Usage Report definition — hourly, resource-level granularity, Parquet
# for direct Athena/Glue compatibility.
resource "aws_cur_report_definition" "this" {
  report_name                = var.report_name
  time_unit                  = "HOURLY"
  format                     = "Parquet"
  compression                = "Parquet"
  additional_schema_elements = ["RESOURCES"]
  s3_bucket                  = aws_s3_bucket.cur.id
  s3_prefix                  = "cur"
  s3_region                  = "us-east-1" # CUR must be created in us-east-1
  report_versioning          = "OVERWRITE_REPORT"

  depends_on = [aws_s3_bucket_policy.cur_delivery]
}

output "cur_bucket_name" {
  value = aws_s3_bucket.cur.bucket
}

output "cur_bucket_arn" {
  value = aws_s3_bucket.cur.arn
}

output "cur_s3_prefix" {
  value = "cur"
}
