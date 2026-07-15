variable "cur_bucket_name" {
  type = string
}

variable "cur_s3_prefix" {
  type = string
}

variable "database_name" {
  type    = string
  default = "cur_database"
}

variable "athena_results_bucket_name" {
  description = "S3 bucket for Athena query results"
  type        = string
}

resource "aws_s3_bucket" "athena_results" {
  bucket = var.athena_results_bucket_name

  tags = {
    Purpose = "athena-query-results"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "athena_results" {
  bucket = aws_s3_bucket.athena_results.id

  rule {
    id     = "expire-query-results"
    status = "Enabled"

    expiration {
      days = 30
    }
  }
}

resource "aws_glue_catalog_database" "cur" {
  name = var.database_name
}

resource "aws_iam_role" "glue_crawler" {
  name = "cur-glue-crawler-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "glue.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue_crawler.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

resource "aws_iam_role_policy" "glue_s3_read" {
  name = "cur-glue-s3-read"
  role = aws_iam_role.glue_crawler.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:GetObject", "s3:ListBucket"]
      Resource = [
        "arn:aws:s3:::${var.cur_bucket_name}",
        "arn:aws:s3:::${var.cur_bucket_name}/${var.cur_s3_prefix}/*"
      ]
    }]
  })
}

resource "aws_glue_crawler" "cur" {
  name          = "cur-crawler"
  role          = aws_iam_role.glue_crawler.arn
  database_name = aws_glue_catalog_database.cur.name

  s3_target {
    path = "s3://${var.cur_bucket_name}/${var.cur_s3_prefix}/"
  }

  # Run nightly — CUR data is delivered at most a few times a day.
  schedule = "cron(0 6 * * ? *)"

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }
}

resource "aws_athena_workgroup" "cost_optimization" {
  name = "cost-optimization"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true

    result_configuration {
      output_location = "s3://${aws_s3_bucket.athena_results.bucket}/results/"
    }
  }
}

output "glue_database_name" {
  value = aws_glue_catalog_database.cur.name
}

output "athena_workgroup_name" {
  value = aws_athena_workgroup.cost_optimization.name
}
