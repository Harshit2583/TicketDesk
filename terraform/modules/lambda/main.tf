# =============================================================================
# Module: Serverless Thumbnail Generator (Lambda + Least-Privilege IAM + Trigger)
# =============================================================================
# Triggered by S3 `ObjectCreated:*` events ONLY on the `uploads/` prefix.
# Writes resized PNG thumbnails to `thumbnails/` — never back to `uploads/`,
# preventing infinite trigger loops.
# =============================================================================

variable "name_prefix" { type = string }
variable "aws_region" { type = string }
variable "account_id" { type = string }
variable "attachments_bucket_id" { type = string }
variable "attachments_bucket_arn" { type = string }
variable "lambda_zip_path" { type = string }
variable "thumbnail_max_size" { type = number }
variable "log_retention_days" { type = number }

# Finite retention CloudWatch Log Group created BEFORE Lambda so logs never
# default to "Never expire" (cost & compliance requirement).
resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.name_prefix}-thumbnail"
  retention_in_days = var.log_retention_days
}

# IAM trust policy allowing ONLY AWS Lambda to assume this role
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${var.name_prefix}-thumbnail-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# Least-privilege IAM policy:
# - Write logs ONLY to this function's own CloudWatch log group
# - Read objects ONLY from `uploads/*`
# - Write objects ONLY to `thumbnails/*`
# Strictly NO "*" actions or "*" resources.
data "aws_iam_policy_document" "lambda_permissions" {
  statement {
    sid    = "CloudWatchLogsWrite"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["${aws_cloudwatch_log_group.lambda.arn}:*"]
  }

  statement {
    sid       = "ReadUploadedImages"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${var.attachments_bucket_arn}/uploads/*"]
  }

  statement {
    sid       = "WriteThumbnailsOnly"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${var.attachments_bucket_arn}/thumbnails/*"]
  }
}

resource "aws_iam_role_policy" "lambda" {
  name   = "${var.name_prefix}-thumbnail-lambda-policy"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda_permissions.json
}

resource "aws_lambda_function" "thumbnail" {
  function_name    = "${var.name_prefix}-thumbnail"
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.12"
  handler          = "handler.handler"
  filename         = var.lambda_zip_path
  source_code_hash = filebase64sha256(var.lambda_zip_path)
  timeout          = 30
  memory_size      = 512 # Extra memory gives faster Pillow image resizing CPU

  environment {
    variables = {
      UPLOADS_PREFIX     = "uploads/"
      THUMBNAILS_PREFIX  = "thumbnails/"
      THUMBNAIL_MAX_SIZE = tostring(var.thumbnail_max_size)
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy.lambda
  ]
}

# Resource-based permission allowing ONLY our attachments bucket to invoke this Lambda
resource "aws_lambda_permission" "allow_s3" {
  statement_id   = "AllowExecutionFromAttachmentsS3"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.thumbnail.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = var.attachments_bucket_arn
  source_account = var.account_id
}

# S3 event notification filtered strictly to `uploads/` prefix
resource "aws_s3_bucket_notification" "uploads_trigger" {
  bucket = var.attachments_bucket_id

  lambda_function {
    lambda_function_arn = aws_lambda_function.thumbnail.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "uploads/"
  }

  depends_on = [aws_lambda_permission.allow_s3]
}

output "lambda_function_name" { value = aws_lambda_function.thumbnail.function_name }
output "lambda_function_arn" { value = aws_lambda_function.thumbnail.arn }
