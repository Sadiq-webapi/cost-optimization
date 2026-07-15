variable "lambda_zip_path" {
  description = "Path to the zipped cleanup Lambda deployment package"
  type        = string
}

variable "sns_topic_arn" {
  description = "SNS topic to report cleanup findings/actions to"
  type        = string
}

variable "dry_run" {
  description = "If true, only report findings via SNS without deleting anything"
  type        = bool
  default     = true
}

variable "schedule_expression" {
  type    = string
  default = "cron(0 9 ? * MON *)" # weekly, Monday 9am
}

resource "aws_iam_role" "cleanup_lambda" {
  name = "unused-resource-cleanup-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "cleanup_basic_exec" {
  role       = aws_iam_role.cleanup_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "cleanup_permissions" {
  name = "unused-resource-cleanup-permissions"
  role = aws_iam_role.cleanup_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeVolumes",
          "ec2:DeleteVolume",
          "ec2:DescribeAddresses",
          "ec2:ReleaseAddress",
          "ec2:DescribeSnapshots",
          "ec2:DeleteSnapshot",
          "elasticloadbalancing:DescribeLoadBalancers",
          "elasticloadbalancing:DescribeTargetGroups",
          "elasticloadbalancing:DeleteLoadBalancer"
        ]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = var.sns_topic_arn
      }
    ]
  })
}

resource "aws_lambda_function" "cleanup" {
  function_name    = "unused-resource-cleanup"
  role             = aws_iam_role.cleanup_lambda.arn
  handler          = "handler.handler"
  runtime          = "python3.12"
  timeout          = 300
  filename         = var.lambda_zip_path
  source_code_hash = filebase64sha256(var.lambda_zip_path)

  environment {
    variables = {
      SNS_TOPIC_ARN = var.sns_topic_arn
      DRY_RUN       = tostring(var.dry_run)
    }
  }
}

resource "aws_cloudwatch_event_rule" "weekly_cleanup" {
  name                = "weekly-unused-resource-cleanup"
  schedule_expression = var.schedule_expression
}

resource "aws_cloudwatch_event_target" "cleanup_target" {
  rule = aws_cloudwatch_event_rule.weekly_cleanup.name
  arn  = aws_lambda_function.cleanup.arn
}

resource "aws_lambda_permission" "allow_eventbridge" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.cleanup.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.weekly_cleanup.arn
}

output "lambda_function_name" {
  value = aws_lambda_function.cleanup.function_name
}
