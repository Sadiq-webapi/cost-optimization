variable "lambda_zip_path" {
  description = "Path to the zipped scheduler Lambda deployment package"
  type        = string
}

variable "schedule_tag_key" {
  description = "Tag key used to opt resources into the schedule, e.g. 'auto-schedule'"
  type        = string
  default     = "auto-schedule"
}

variable "stop_schedule_expression" {
  description = "When to stop non-prod resources, e.g. weekday evenings"
  type        = string
  default     = "cron(0 20 * * MON-FRI *)"
}

variable "start_schedule_expression" {
  description = "When to start non-prod resources, e.g. weekday mornings"
  type        = string
  default     = "cron(0 7 * * MON-FRI *)"
}

resource "aws_iam_role" "scheduler_lambda" {
  name = "resource-scheduler-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "scheduler_basic_exec" {
  role       = aws_iam_role.scheduler_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "scheduler_permissions" {
  name = "resource-scheduler-permissions"
  role = aws_iam_role.scheduler_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ec2:StartInstances",
          "ec2:StopInstances",
          "rds:DescribeDBInstances",
          "rds:StartDBInstance",
          "rds:StopDBInstance"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_lambda_function" "scheduler" {
  function_name    = "non-prod-resource-scheduler"
  role             = aws_iam_role.scheduler_lambda.arn
  handler          = "handler.handler"
  runtime          = "python3.12"
  timeout          = 120
  filename         = var.lambda_zip_path
  source_code_hash = filebase64sha256(var.lambda_zip_path)

  environment {
    variables = {
      SCHEDULE_TAG_KEY = var.schedule_tag_key
    }
  }
}

resource "aws_cloudwatch_event_rule" "stop" {
  name                = "non-prod-stop-schedule"
  schedule_expression = var.stop_schedule_expression
}

resource "aws_cloudwatch_event_target" "stop" {
  rule = aws_cloudwatch_event_rule.stop.name
  arn  = aws_lambda_function.scheduler.arn
  input = jsonencode({ action = "stop" })
}

resource "aws_lambda_permission" "allow_stop_rule" {
  statement_id  = "AllowStopRuleInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.scheduler.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.stop.arn
}

resource "aws_cloudwatch_event_rule" "start" {
  name                = "non-prod-start-schedule"
  schedule_expression = var.start_schedule_expression
}

resource "aws_cloudwatch_event_target" "start" {
  rule = aws_cloudwatch_event_rule.start.name
  arn  = aws_lambda_function.scheduler.arn
  input = jsonencode({ action = "start" })
}

resource "aws_lambda_permission" "allow_start_rule" {
  statement_id  = "AllowStartRuleInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.scheduler.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.start.arn
}

output "lambda_function_name" {
  value = aws_lambda_function.scheduler.function_name
}
