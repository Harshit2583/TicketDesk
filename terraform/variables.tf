# =============================================================================
# Input Variables (Zero hardcoded deployment values)
# =============================================================================
# Supply values via `terraform.tfvars` (never committed) or `-var` flags.
# See `terraform.tfvars.example` for a ready-to-copy template.
# =============================================================================

variable "prefix" {
  description = "Short resource name prefix, e.g. 'tkt-jd' (lowercase letters, numbers, hyphens)."
  type        = string
}

variable "aws_region" {
  description = "AWS region to deploy all regional resources into."
  type        = string
}

variable "project" {
  description = "Mandatory Project tag applied to every AWS resource."
  type        = string
}

variable "owner" {
  description = "Mandatory Owner tag applied to every AWS resource."
  type        = string
}

variable "environment" {
  description = "Mandatory Environment tag (e.g., dev, staging, prod)."
  type        = string
}

variable "cost_center" {
  description = "Mandatory CostCenter tag for billing allocation."
  type        = string
}

# --- Networking ---
variable "vpc_cidr" {
  description = "CIDR block for the VPC (must be large enough to carve 2 public + 2 private subnets)."
  type        = string
  default     = "10.20.0.0/16"
}

variable "single_nat_gateway" {
  description = "If true, creates 1 NAT Gateway (lower dev cost). Set false for 1 NAT per AZ (HA prod)."
  type        = bool
  default     = true
}

# --- Database (RDS PostgreSQL) ---
variable "db_name" {
  description = "Initial PostgreSQL database name."
  type        = string
  default     = "ticketdesk"
}

variable "db_username" {
  description = "Master username for RDS PostgreSQL (password is auto-generated & stored in Secrets Manager)."
  type        = string
  default     = "ticketadmin"
}

variable "db_instance_class" {
  description = "RDS instance class. Changing this in place may trigger brief DB downtime."
  type        = string
  default     = "db.t4g.micro"
}

variable "db_allocated_storage" {
  description = "Initial RDS gp3 storage size in GB."
  type        = number
  default     = 20
}

variable "db_engine_version" {
  description = "PostgreSQL major.minor engine version."
  type        = string
  default     = "16.4"
}

variable "backup_retention_period" {
  description = "Automated RDS backup retention in days (must be > 0 for recovery; 7 is recommended)."
  type        = number
  default     = 7
  validation {
    condition     = var.backup_retention_period >= 1 && var.backup_retention_period <= 35
    error_message = "backup_retention_period must be between 1 and 35 days."
  }
}

# --- Compute (ECS Fargate) ---
variable "container_port" {
  description = "Port exposed by the Spring Boot container."
  type        = number
  default     = 8080
}

variable "container_image_tag" {
  description = "Exact Docker image tag (git commit SHA — never 'latest')."
  type        = string
}

variable "ecs_cpu" {
  description = "Fargate task CPU units (e.g., 256, 512, 1024)."
  type        = number
  default     = 512
}

variable "ecs_memory" {
  description = "Fargate task memory in MiB (must match valid Fargate CPU/memory combinations)."
  type        = number
  default     = 1024
}

variable "ecs_desired_count" {
  description = "Desired number of running ECS Fargate tasks. Set >= 2 for AZ redundancy."
  type        = number
  default     = 1
}

# --- Serverless Thumbnail Generator ---
variable "lambda_zip_path" {
  description = "Path to the packaged Lambda zip file produced by /lambda-thumbnail/package.sh or .ps1."
  type        = string
  default     = "./lambda_thumbnail.zip"
}

variable "thumbnail_max_size" {
  description = "Maximum width/height in pixels for generated PNG thumbnails."
  type        = number
  default     = 256
}

# --- Observability ---
variable "log_retention_days" {
  description = "Finite CloudWatch Log Group retention in days (never 'never expire')."
  type        = number
  default     = 14
  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365], var.log_retention_days)
    error_message = "log_retention_days must be a valid finite CloudWatch retention period."
  }
}

variable "alarm_email" {
  description = "Optional email address subscribed to CloudWatch Alarm SNS notifications."
  type        = string
  default     = ""
}

variable "alb_5xx_threshold" {
  description = "5xx error count threshold per 5-minute window to trigger Alarm 1."
  type        = number
  default     = 5
}

variable "rds_cpu_threshold" {
  description = "RDS CPU percentage threshold over 2 evaluation periods to trigger Alarm 3."
  type        = number
  default     = 80
}

# --- Lifecycle / Teardown Safety ---
variable "deletion_protection" {
  description = "Protect RDS & ALB from accidental deletion. Keep false for demo stacks so `terraform destroy` works cleanly; true for prod."
  type        = bool
  default     = false
}

variable "force_destroy" {
  description = "Allow `terraform destroy` to empty S3 buckets & ECR repositories cleanly."
  type        = bool
  default     = true
}

# --- Optional GitHub Actions OIDC Integration ---
variable "github_repo" {
  description = "Optional 'owner/repo' string to create an OIDC deploy role for GitHub Actions (leave empty to skip)."
  type        = string
  default     = ""
}
