# =============================================================================
# Module: CDN (CloudFront + Origin Access Control + SPA Routing + S3 CORS)
# =============================================================================
# - Serves React SPA static assets from the PRIVATE frontend S3 bucket via OAC.
# - Routes `/api/*` directly to the Application Load Balancer with caching OFF.
# - Uses a CloudFront Function on the default S3 behavior so SPA deep links fall
#   back to `/index.html` WITHOUT ever masking real 403/404 JSON from `/api/*`.
# - Configures attachments S3 CORS strictly for the CloudFront origin (plus
#   localhost:5173 for local development).
# =============================================================================

variable "name_prefix" { type = string }
variable "frontend_bucket_id" { type = string }
variable "frontend_bucket_arn" { type = string }
variable "frontend_bucket_domain" { type = string }
variable "attachments_bucket_id" { type = string }
variable "alb_dns_name" { type = string }
variable "ssm_param_prefix" { type = string }

# AWS managed CloudFront policies (avoids fragile hardcoded IDs)
data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_cache_policy" "caching_disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "all_viewer" {
  name = "Managed-AllViewerExceptHostHeader"
}

# Origin Access Control (modern SigV4 replacement for legacy OAI)
resource "aws_cloudfront_origin_access_control" "frontend" {
  name                              = "${var.name_prefix}-frontend-oac"
  description                       = "Restricts frontend S3 access strictly to CloudFront"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Viewer-request CloudFront Function for SPA client-side routing on non-API paths
resource "aws_cloudfront_function" "spa_rewrite" {
  name    = "${var.name_prefix}-spa-rewrite"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = <<-EOF
    function handler(event) {
      var request = event.request;
      var uri = request.uri;
      if (uri.endsWith('/')) {
        request.uri += 'index.html';
      } else if (!uri.includes('.')) {
        request.uri = '/index.html';
      }
      return request;
    }
  EOF
}

resource "aws_cloudfront_distribution" "this" {
  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "index.html"
  price_class         = "PriceClass_100" # Cost-effective North America + Europe edge nodes
  comment             = "${var.name_prefix} TicketDesk distribution"

  # Origin 1: Private S3 frontend bucket accessed via OAC
  origin {
    domain_name              = var.frontend_bucket_domain
    origin_id                = "s3-frontend"
    origin_access_control_id = aws_cloudfront_origin_access_control.frontend.id
  }

  # Origin 2: Application Load Balancer for dynamic REST API traffic
  origin {
    domain_name = var.alb_dns_name
    origin_id   = "alb-backend"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only" # Use https-only once ACM cert is added to ALB
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Default behavior: serve static React SPA from S3 with HTTPS enforcement
  default_cache_behavior {
    target_origin_id       = "s3-frontend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD", "OPTIONS"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_optimized.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.spa_rewrite.arn
    }
  }

  # API behavior: forward ALL HTTP methods uncached to ALB
  ordered_cache_behavior {
    path_pattern             = "/api/*"
    target_origin_id         = "alb-backend"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    compress                 = false
    cache_policy_id          = data.aws_cloudfront_cache_policy.caching_disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.all_viewer.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

# Frontend S3 bucket policy: ONLY this CloudFront distribution may read objects
data "aws_iam_policy_document" "frontend_oac_policy" {
  statement {
    sid       = "AllowCloudFrontOacReadOnly"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${var.frontend_bucket_arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.this.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "frontend" {
  bucket = var.frontend_bucket_id
  policy = data.aws_iam_policy_document.frontend_oac_policy.json
}

# Attachments S3 CORS: allows browser presigned PUT uploads directly from CloudFront
resource "aws_s3_bucket_cors_configuration" "attachments" {
  bucket = var.attachments_bucket_id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["PUT", "GET", "HEAD"]
    allowed_origins = [
      "https://${aws_cloudfront_distribution.this.domain_name}",
      "http://localhost:5173"
    ]
    expose_headers  = ["ETag"]
    max_age_seconds = 3000
  }
}

# Store the deployed CloudFront origin in SSM Parameter Store for backend CORS config
resource "aws_ssm_parameter" "allowed_origins" {
  name  = "${var.ssm_param_prefix}/allowed_origins"
  type  = "String"
  value = "https://${aws_cloudfront_distribution.this.domain_name}"
}

output "cloudfront_distribution_id" { value = aws_cloudfront_distribution.this.id }
output "cloudfront_domain_name" { value = aws_cloudfront_distribution.this.domain_name }
output "cloudfront_url" { value = "https://${aws_cloudfront_distribution.this.domain_name}" }
