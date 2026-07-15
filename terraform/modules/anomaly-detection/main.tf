variable "sns_topic_name" {
  type    = string
  default = "cost-anomaly-alerts"
}

variable "alert_email" {
  description = "Email address to subscribe to cost anomaly alerts (optional)"
  type        = string
  default     = ""
}

variable "lambda_zip_path" {
  description = "Path to the zipped anomaly-detection Lambda deployment package"
  type        = string
}

variable "database_name" {
  type = string
}

variable "athena_workgroup_name" {
  type = string
}

variable "athena_results_bucket_arn" {
  type = string
}

resource "aws_sns_topic" "cost_alerts" {
  name = var.sns_topic_name
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.cost_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Native AWS Cost Anomaly Detection (in addition to / instead of the custom Lambda)
resource "aws_ce_anomaly_monitor" "this" {
  name              = "account-cost-monitor"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
}

resource "aws_ce_anomaly_subscription" "this" {
  name      = "cost-anomaly-subscription"
  frequency = "DAILY"

  monitor_arn_list = [aws_ce_anomaly_monitor.this.arn]

  subscriber {
    type    = "SNS"
    address = aws_sns_topic.cost_alerts.arn
  }

  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      values        = ["100"] # alert on anomalies with $100+ impact — tune per account
      match_options = ["GREATER_THAN_OR_EQUAL"]
    }
  }
}

# Custom Lambda for baseline-comparison anomaly detection over Athena/CUR data
resource "aws_iam_role" "anomaly_lambda" {
  name = "cost-anomaly-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "anomaly_basic_exec" {
  role       = aws_iam_role.anomaly_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "anomaly_lambda_permissions" {
  name = "cost-anomaly-lambda-permissions"
  role = aws_iam_role.anomaly_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["athena:StartQueryExecution", "athena:GetQueryExecution", "athena:GetQueryResults"]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["glue:GetTable", "glue:GetDatabase", "glue:GetPartitions"]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
        Resource = [var.athena_results_bucket_arn, "${var.athena_results_bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.cost_alerts.arn
      }
    ]
  })
}

resource "aws_lambda_function" "anomaly_detection" {
  function_name    = "cost-anomaly-detection"
  role             = aws_iam_role.anomaly_lambda.arn
  handler          = "handler.handler"
  runtime          = "python3.12"
  timeout          = 60
  filename         = var.lambda_zip_path
  source_code_hash = filebase64sha256(var.lambda_zip_path)

  environment {
    variables = {
      GLUE_DATABASE     = var.database_name
      ATHENA_WORKGROUP  = var.athena_workgroup_name
      SNS_TOPIC_ARN     = aws_sns_topic.cost_alerts.arn
      ANOMALY_THRESHOLD_PCT = "30"
    }
  }
}

resource "aws_cloudwatch_event_rule" "daily_anomaly_check" {
  name                = "daily-cost-anomaly-check"
  schedule_expression = "cron(0 8 * * ? *)"
}

resource "aws_cloudwatch_event_target" "anomaly_lambda_target" {
  rule = aws_cloudwatch_event_rule.daily_anomaly_check.name
  arn  = aws_lambda_function.anomaly_detection.arn
}

resource "aws_lambda_permission" "allow_eventbridge" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.anomaly_detection.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.daily_anomaly_check.arn
}

output "sns_topic_arn" {
  value = aws_sns_topic.cost_alerts.arn
}
