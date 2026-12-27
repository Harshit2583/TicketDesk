# =============================================================================
# Outputs (Feed directly into GitHub Actions variables & smoke tests)
# =============================================================================

output "cloudfront_url" {
  description = "Public HTTPS URL for the TicketDesk app (serves React SPA + /api/*)."
  value       = module.cdn.cloudfront_url
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID for cache invalidation in CI/CD."
  value       = module.cdn.cloudfront_distribution_id
}

output "alb_dns_name" {
  description = "Direct ALB DNS name (used as CloudFront origin for /api/*)."
  value       = module.compute.alb_dns_name
}

output "ecr_repository_url" {
  description = "ECR repository URL to push SHA-tagged backend images."
  value       = module.compute.ecr_repository_url
}

output "ecs_cluster_name" {
  description = "ECS Fargate cluster name."
  value       = module.compute.ecs_cluster_name
}

output "ecs_service_name" {
  description = "ECS Fargate service name."
  value       = module.compute.ecs_service_name
}

output "ecs_task_family" {
  description = "ECS task definition family name."
  value       = module.compute.ecs_task_family
}

output "frontend_bucket_name" {
  description = "Private S3 bucket hosting the React Vite dist/ build."
  value       = module.storage.frontend_bucket_id
}

output "attachments_bucket_name" {
  description = "Private S3 bucket for ticket attachments and generated thumbnails."
  value       = module.storage.attachments_bucket_id
}

output "rds_endpoint" {
  description = "Private RDS PostgreSQL endpoint (unreachable from internet)."
  value       = module.data.db_endpoint
}

output "db_secret_arn" {
  description = "AWS Secrets Manager ARN holding RDS credentials."
  value       = module.data.db_secret_arn
}

output "ssm_param_prefix" {
  description = "SSM Parameter Store prefix for non-secret app config."
  value       = module.data.ssm_param_prefix
}

output "lambda_function_name" {
  description = "Lambda thumbnail generator function name."
  value       = module.lambda.lambda_function_name
}

output "sns_alarm_topic_arn" {
  description = "SNS topic ARN receiving CloudWatch Alarm notifications."
  value       = module.observability.sns_topic_arn
}

output "cloudwatch_dashboard_url" {
  description = "Direct AWS Console link to the TicketDesk CloudWatch Dashboard."
  value       = module.observability.dashboard_url
}

output "github_deploy_role_arn" {
  description = "IAM role ARN for GitHub Actions OIDC (empty if github_repo variable was not set)."
  value       = var.github_repo != "" ? aws_iam_role.github_deploy[0].arn : ""
}
