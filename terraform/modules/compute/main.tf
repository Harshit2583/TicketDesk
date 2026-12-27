# =============================================================================
# Module: Compute (ECR + ALB + ECS Fargate + Least-Privilege IAM Roles)
# =============================================================================
# - ECR repository has image scanning enabled on push.
# - ALB lives in public subnets and health-checks `/api/health`.
# - ECS Fargate tasks run in PRIVATE subnets (`assign_public_ip = false`).
# - IAM execution role & task role follow strict least privilege — ZERO "*"
#   actions on "*" resources anywhere.
# =============================================================================

variable "name_prefix" { type = string }
variable "aws_region" { type = string }
variable "account_id" { type = string }
variable "vpc_id" { type = string }
variable "public_subnet_ids" { type = list(string) }
variable "private_subnet_ids" { type = list(string) }
variable "alb_sg_id" { type = string }
variable "ecs_sg_id" { type = string }
variable "container_port" { type = number }
variable "container_image_tag" { type = string }
variable "ecs_cpu" { type = number }
variable "ecs_memory" { type = number }
variable "ecs_desired_count" { type = number }
variable "db_secret_arn" { type = string }
variable "ssm_param_prefix" { type = string }
variable "attachments_bucket_id" { type = string }
variable "attachments_bucket_arn" { type = string }
variable "log_retention_days" { type = number }
variable "deletion_protection" { type = bool }
variable "force_destroy" { type = bool }

# --- ECR Repository (with scan_on_push) ---
resource "aws_ecr_repository" "backend" {
  name                 = "${var.name_prefix}-backend"
  image_tag_mutability = "IMMUTABLE" # Prevents overwriting a deployed commit SHA tag
  force_delete         = var.force_destroy

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

# Keep the 10 most recent container images to prevent unbounded ECR storage cost
resource "aws_ecr_lifecycle_policy" "backend" {
  repository = aws_ecr_repository.backend.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Retain last 10 tagged images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

# --- CloudWatch Log Group (Finite Retention) ---
resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${var.name_prefix}-backend"
  retention_in_days = var.log_retention_days
}

# --- IAM AssumeRole Policy for ECS Tasks ---
data "aws_iam_policy_document" "ecs_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# 1. Task EXECUTION Role (used by the ECS control plane to start the container)
resource "aws_iam_role" "ecs_execution" {
  name               = "${var.name_prefix}-ecs-execution-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

data "aws_iam_policy_document" "ecs_execution_policy" {
  # ECR auth token is an account-global action that AWS requires "*" resource for
  statement {
    sid       = "EcrAuthToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  # Pull images strictly from this app's ECR repository
  statement {
    sid    = "EcrPullAppRepo"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage"
    ]
    resources = [aws_ecr_repository.backend.arn]
  }

  # Write container logs strictly to this app's CloudWatch log group
  statement {
    sid    = "WriteEcsLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["${aws_cloudwatch_log_group.ecs.arn}:*"]
  }

  # Inject DB credentials strictly from this app's Secrets Manager secret
  statement {
    sid       = "ReadDbSecretForInjection"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [var.db_secret_arn]
  }
}

resource "aws_iam_role_policy" "ecs_execution" {
  name   = "${var.name_prefix}-ecs-execution-policy"
  role   = aws_iam_role.ecs_execution.id
  policy = data.aws_iam_policy_document.ecs_execution_policy.json
}

# 2. Task ROLE (used by the Spring Boot application code itself at runtime)
resource "aws_iam_role" "ecs_task" {
  name               = "${var.name_prefix}-ecs-task-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

data "aws_iam_policy_document" "ecs_task_policy" {
  # S3 presigned PUT/GET/HeadObject strictly on the attachments bucket objects
  statement {
    sid    = "AttachmentsBucketAccess"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject"
    ]
    resources = [
      "${var.attachments_bucket_arn}/uploads/*",
      "${var.attachments_bucket_arn}/thumbnails/*"
    ]
  }

  statement {
    sid       = "ListThumbnailsPrefixForHeadObject"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [var.attachments_bucket_arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["thumbnails/*"]
    }
  }

  # Allow Spring Boot SDK v2 initializer to read DB secret & SSM config at startup
  statement {
    sid       = "ReadDbSecretRuntime"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [var.db_secret_arn]
  }

  statement {
    sid    = "ReadAppSsmParams"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath"
    ]
    resources = [
      "arn:aws:ssm:${var.aws_region}:${var.account_id}:parameter${var.ssm_param_prefix}",
      "arn:aws:ssm:${var.aws_region}:${var.account_id}:parameter${var.ssm_param_prefix}/*"
    ]
  }
}

resource "aws_iam_role_policy" "ecs_task" {
  name   = "${var.name_prefix}-ecs-task-policy"
  role   = aws_iam_role.ecs_task.id
  policy = data.aws_iam_policy_document.ecs_task_policy.json
}

# --- Application Load Balancer (in Public Subnets) ---
resource "aws_lb" "this" {
  name                       = substr("${var.name_prefix}-alb", 0, 32)
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [var.alb_sg_id]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true
  enable_deletion_protection = var.deletion_protection
}

resource "aws_lb_target_group" "backend" {
  name                 = substr("${var.name_prefix}-tg", 0, 32)
  port                 = var.container_port
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "ip" # Required for ECS Fargate awsvpc networking mode
  deregistration_delay = 20   # Matches Spring Boot graceful shutdown timeout

  health_check {
    enabled             = true
    path                = "/api/health"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend.arn
  }
}

# --- ECS Fargate Cluster, Task Definition, and Service ---
resource "aws_ecs_cluster" "this" {
  name = "${var.name_prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_ecs_task_definition" "backend" {
  family                   = "${var.name_prefix}-backend"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = tostring(var.ecs_cpu)
  memory                   = tostring(var.ecs_memory)
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([{
    name      = "ticketdesk-backend"
    image     = "${aws_ecr_repository.backend.repository_url}:${var.container_image_tag}"
    essential = true

    # Wait up to 30s on SIGTERM so Spring Boot graceful shutdown finishes active requests
    stopTimeout = 30

    portMappings = [{
      containerPort = var.container_port
      hostPort      = var.container_port
      protocol      = "tcp"
    }]

    # Non-secret configuration passed via environment variables
    environment = [
      { name = "AWS_REGION", value = var.aws_region },
      { name = "SERVER_PORT", value = tostring(var.container_port) },
      { name = "DB_SECRET_ARN", value = var.db_secret_arn },
      { name = "SSM_PARAM_PREFIX", value = var.ssm_param_prefix },
      { name = "S3_ATTACHMENTS_BUCKET", value = var.attachments_bucket_id }
    ]

    # Secrets injected directly from AWS Secrets Manager JSON keys by ECS at container start
    secrets = [
      { name = "DB_USERNAME", valueFrom = "${var.db_secret_arn}:username::" },
      { name = "DB_PASSWORD", valueFrom = "${var.db_secret_arn}:password::" },
      { name = "DB_URL", valueFrom = "${var.db_secret_arn}:url::" }
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.ecs.name
        awslogs-region        = var.aws_region
        awslogs-stream-prefix = "ecs"
      }
    }
  }])
}

resource "aws_ecs_service" "backend" {
  name            = "${var.name_prefix}-backend-svc"
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.backend.arn
  desired_count   = var.ecs_desired_count
  launch_type     = "FARGATE"

  # Roll back automatically if a newly deployed task fails health checks
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [var.ecs_sg_id]
    assign_public_ip = false # Tasks live strictly inside private subnets
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.backend.arn
    container_name   = "ticketdesk-backend"
    container_port   = var.container_port
  }

  # Allow CI/CD pipeline to update task definitions without Terraform reverting them
  lifecycle {
    ignore_changes = [task_definition]
  }

  depends_on = [aws_lb_listener.http]
}

output "ecr_repository_url" { value = aws_ecr_repository.backend.repository_url }
output "ecr_repository_name" { value = aws_ecr_repository.backend.name }
output "alb_dns_name" { value = aws_lb.this.dns_name }
output "alb_arn_suffix" { value = aws_lb.this.arn_suffix }
output "target_group_arn_suffix" { value = aws_lb_target_group.backend.arn_suffix }
output "ecs_cluster_name" { value = aws_ecs_cluster.this.name }
output "ecs_service_name" { value = aws_ecs_service.backend.name }
output "ecs_task_family" { value = aws_ecs_task_definition.backend.family }
