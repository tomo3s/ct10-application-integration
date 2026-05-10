terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

locals {
  bucket_name = "${var.project_name}-${data.aws_caller_identity.current.account_id}"
  input_key   = "input/sales_202401.csv"
  report_key  = "reports/sales_report_202401.txt"

  aggregate_name = "${var.project_name}-aggregate"
  report_name    = "${var.project_name}-generate-report"
  mail_name      = "${var.project_name}-send-mail"

  queue_name    = "${var.project_name}-mail-queue"
  dlq_name      = "${var.project_name}-mail-dlq"
  sfn_name      = "${var.project_name}-workflow"
  schedule_name = "${var.project_name}-monthly-schedule"
}

resource "aws_s3_bucket" "this" {
  bucket = local.bucket_name
}

resource "aws_s3_object" "sales_csv" {
  bucket       = aws_s3_bucket.this.id
  key          = local.input_key
  source       = "${path.module}/sales_202401.csv"
  etag         = filemd5("${path.module}/sales_202401.csv")
  content_type = "text/csv"
}

resource "aws_sqs_queue" "dlq" {
  name = local.dlq_name
}

resource "aws_sqs_queue" "main" {
  name                       = local.queue_name
  visibility_timeout_seconds = 180

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 3
  })
}

data "archive_file" "aggregate_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda/aggregate_sales.py"
  output_path = "${path.module}/lambda/aggregate_sales.zip"
}

data "archive_file" "report_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda/generate_report.py"
  output_path = "${path.module}/lambda/generate_report.zip"
}

data "archive_file" "mail_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda/send_email.py"
  output_path = "${path.module}/lambda/send_email.zip"
}

resource "aws_iam_role" "lambda_role" {
  name = "${var.project_name}-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "lambda_policy" {
  name = "${var.project_name}-lambda-policy"
  role = aws_iam_role.lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject"
        ]
        Resource = "${aws_s3_bucket.this.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "ses:SendEmail",
          "ses:SendRawEmail"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes",
          "sqs:ChangeMessageVisibility"
        ]
        Resource = aws_sqs_queue.main.arn
      }
    ]
  })
}

resource "aws_lambda_function" "aggregate" {
  function_name    = local.aggregate_name
  filename         = data.archive_file.aggregate_zip.output_path
  source_code_hash = data.archive_file.aggregate_zip.output_base64sha256
  role             = aws_iam_role.lambda_role.arn
  handler          = "aggregate_sales.lambda_handler"
  runtime          = "python3.12"
  timeout          = 60

  environment {
    variables = {
      BUCKET_NAME = aws_s3_bucket.this.id
      INPUT_KEY   = local.input_key
    }
  }
}

resource "aws_lambda_function" "generate_report" {
  function_name    = local.report_name
  filename         = data.archive_file.report_zip.output_path
  source_code_hash = data.archive_file.report_zip.output_base64sha256
  role             = aws_iam_role.lambda_role.arn
  handler          = "generate_report.lambda_handler"
  runtime          = "python3.12"
  timeout          = 60

  environment {
    variables = {
      BUCKET_NAME = aws_s3_bucket.this.id
      REPORT_KEY  = local.report_key
    }
  }
}

resource "aws_lambda_function" "send_email" {
  function_name    = local.mail_name
  filename         = data.archive_file.mail_zip.output_path
  source_code_hash = data.archive_file.mail_zip.output_base64sha256
  role             = aws_iam_role.lambda_role.arn
  handler          = "send_email.lambda_handler"
  runtime          = "python3.12"
  timeout          = 30

  environment {
    variables = {
      BUCKET_NAME     = aws_s3_bucket.this.id
      SENDER_EMAIL    = var.sender_email
      RECIPIENT_EMAIL = var.recipient_email
    }
  }
}

resource "aws_lambda_event_source_mapping" "sqs_to_mail_lambda" {
  event_source_arn = aws_sqs_queue.main.arn
  function_name    = aws_lambda_function.send_email.arn
  batch_size       = 1
  enabled          = true
}

resource "aws_iam_role" "sfn_role" {
  name = "${var.project_name}-sfn-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "states.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "sfn_policy" {
  name = "${var.project_name}-sfn-policy"
  role = aws_iam_role.sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "lambda:InvokeFunction"
        ]
        Resource = [
          aws_lambda_function.aggregate.arn,
          aws_lambda_function.generate_report.arn
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:SendMessage"
        ]
        Resource = aws_sqs_queue.main.arn
      }
    ]
  })
}

resource "aws_sfn_state_machine" "this" {
  name     = local.sfn_name
  role_arn = aws_iam_role.sfn_role.arn

  definition = jsonencode({
    Comment = "Monthly sales report workflow"
    StartAt = "AggregateSales"
    States = {
      AggregateSales = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        OutputPath = "$.Payload"
        Parameters = {
          FunctionName = aws_lambda_function.aggregate.arn
          Payload = {
            bucket = aws_s3_bucket.this.id
            key    = local.input_key
          }
        }
        Next = "GenerateReport"
      }

      GenerateReport = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        OutputPath = "$.Payload"
        Parameters = {
          FunctionName = aws_lambda_function.generate_report.arn
          "Payload.$"  = "$"
        }
        Next = "SendMessageToSqs"
      }

      SendMessageToSqs = {
        Type     = "Task"
        Resource = "arn:aws:states:::sqs:sendMessage"
        Parameters = {
          QueueUrl = aws_sqs_queue.main.url
          MessageBody = {
            "report_key.$" = "$.report_key"
            "subject.$"    = "$.subject"
            "month.$"      = "$.month"
          }
        }
        End = true
      }
    }
  })
}

resource "aws_iam_role" "scheduler_role" {
  name = "${var.project_name}-scheduler-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "scheduler.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "scheduler_policy" {
  name = "${var.project_name}-scheduler-policy"
  role = aws_iam_role.scheduler_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "states:StartExecution"
        ]
        Resource = aws_sfn_state_machine.this.arn
      }
    ]
  })
}

resource "aws_scheduler_schedule" "monthly" {
  name                         = local.schedule_name
  group_name                   = "default"
  schedule_expression          = "cron(0 9 1 * ? *)"
  schedule_expression_timezone = "Asia/Tokyo"
  state                        = "ENABLED"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_sfn_state_machine.this.arn
    role_arn = aws_iam_role.scheduler_role.arn

    input = jsonencode({
      source = "eventbridge-scheduler"
    })
  }
}