# =============================================================================
# Module: Storage (Private S3 Buckets for Attachments & React SPA Frontend)
# =============================================================================
# Both buckets block ALL public access.
# - Attachments bucket: encrypted at rest (SSE-S3 AES256), accessed strictly via
#   short-lived presigned URLs issued by the backend & processed by Lambda.
# - Frontend bucket: encrypted at rest, accessed strictly by CloudFront via OAC
#   (bucket policy is attached by the `cdn` module to avoid circular deps).
# =============================================================================

variable "name_prefix" { type = string }
variable "account_id" { type = string }
variable "force_destroy" { type = bool }

# --- Attachments Bucket ---
resource "aws_s3_bucket" "attachments" {
  bucket = "${var.name_prefix}-attachments-${var.account_id}"
  # When true, `terraform destroy` empties and deletes the bucket cleanly.
  force_destroy = var.force_destroy
}

resource "aws_s3_bucket_public_access_block" "attachments" {
  bucket                  = aws_s3_bucket.attachments.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "attachments" {
  bucket = aws_s3_bucket.attachments.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "attachments" {
  bucket = aws_s3_bucket.attachments.id
  versioning_configuration {
    status = "Enabled"
  }
}

# Abort incomplete multipart uploads after 7 days to avoid orphan storage charges
resource "aws_s3_bucket_lifecycle_configuration" "attachments" {
  bucket = aws_s3_bucket.attachments.id
  rule {
    id     = "abort-incomplete-multipart"
    status = "Enabled"
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# --- Frontend Static Hosting Bucket (NOT public — CloudFront OAC only) ---
resource "aws_s3_bucket" "frontend" {
  bucket        = "${var.name_prefix}-frontend-${var.account_id}"
  force_destroy = var.force_destroy
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket                  = aws_s3_bucket.frontend.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  versioning_configuration {
    status = "Enabled"
  }
}

output "attachments_bucket_id" { value = aws_s3_bucket.attachments.id }
output "attachments_bucket_arn" { value = aws_s3_bucket.attachments.arn }
output "attachments_bucket_domain" { value = aws_s3_bucket.attachments.bucket_regional_domain_name }

output "frontend_bucket_id" { value = aws_s3_bucket.frontend.id }
output "frontend_bucket_arn" { value = aws_s3_bucket.frontend.arn }
output "frontend_bucket_domain" { value = aws_s3_bucket.frontend.bucket_regional_domain_name }
