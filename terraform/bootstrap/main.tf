# =============================================================================
# Remote State Bootstrap (Run ONCE before `terraform init` in /terraform)
# =============================================================================
# Creates the encrypted, versioned S3 bucket and DynamoDB lock table that store
# the main stack's Terraform state safely and prevent concurrent applies.
# =============================================================================

terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.70"
    }
  }
}

variable "aws_region" {
  description = "AWS region hosting the remote state bucket and lock table."
  type        = string
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for Terraform state (e.g., tkt-xx-tfstate-123456789012)."
  type        = string
}

variable "lock_table_name" {
  description = "DynamoDB table name for Terraform state locking (e.g., tkt-xx-tflock)."
  type        = string
}

variable "owner" {
  description = "Mandatory Owner tag value."
  type        = string
}

variable "environment" {
  description = "Mandatory Environment tag value."
  type        = string
  default     = "shared"
}

variable "cost_center" {
  description = "Mandatory CostCenter tag value."
  type        = string
}

variable "project" {
  description = "Mandatory Project tag value."
  type        = string
  default     = "TicketDesk"
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
      Project     = var.project
      Owner       = var.owner
      Environment = var.environment
      CostCenter  = var.cost_center
    }
  }
}

resource "aws_s3_bucket" "tfstate" {
  bucket = var.state_bucket_name
  # Set true only for temporary/demo environments so teardown removes the state bucket cleanly.
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_dynamodb_table" "tflock" {
  name         = var.lock_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
}

output "state_bucket_name" {
  value = aws_s3_bucket.tfstate.bucket
}

output "lock_table_name" {
  value = aws_dynamodb_table.tflock.name
}
