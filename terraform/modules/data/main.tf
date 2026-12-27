# =============================================================================
# Module: Data (Private RDS PostgreSQL + Secrets Manager + SSM Parameter Store)
# =============================================================================
# - RDS lives in private subnets with `publicly_accessible = false`.
# - Storage is encrypted at rest (AES-256 via AWS KMS).
# - Automated backups enabled with non-zero retention (`backup_retention_period`).
# - Random master password generated at apply time and stored strictly inside
#   AWS Secrets Manager — NEVER hardcoded or printed in plain text logs.
# - Non-secret runtime config is stored in SSM Parameter Store.
# =============================================================================

variable "name_prefix" { type = string }
variable "aws_region" { type = string }
variable "private_subnet_ids" { type = list(string) }
variable "rds_sg_id" { type = string }
variable "db_name" { type = string }
variable "db_username" { type = string }
variable "db_instance_class" { type = string }
variable "db_allocated_storage" { type = number }
variable "db_engine_version" { type = string }
variable "backup_retention_period" { type = number }
variable "deletion_protection" { type = bool }
variable "ssm_param_prefix" { type = string }
variable "attachments_bucket_id" { type = string }

# Generates a 28-character password avoiding URI-breaking punctuation
resource "random_password" "db_master" {
  length           = 28
  special          = true
  override_special = "!#$%^&*()-_=+[]"
}

resource "aws_db_subnet_group" "this" {
  name       = "${var.name_prefix}-db-subnets"
  subnet_ids = var.private_subnet_ids

  tags = {
    Name = "${var.name_prefix}-db-subnets"
  }
}

resource "aws_db_instance" "postgres" {
  identifier              = "${var.name_prefix}-postgres"
  engine                  = "postgres"
  engine_version          = var.db_engine_version
  instance_class          = var.db_instance_class
  allocated_storage       = var.db_allocated_storage
  storage_type            = "gp3"
  storage_encrypted       = true # Encryption at rest enabled
  db_name                 = var.db_name
  username                = var.db_username
  password                = random_password.db_master.result
  db_subnet_group_name    = aws_db_subnet_group.this.name
  vpc_security_group_ids  = [var.rds_sg_id]
  publicly_accessible     = false # Strictly unreachable from the public internet
  backup_retention_period = var.backup_retention_period
  backup_window           = "03:00-04:00"
  maintenance_window      = "Sun:04:30-Sun:05:30"
  multi_az                = false # Set true for production HA across 2 AZs
  deletion_protection     = var.deletion_protection
  skip_final_snapshot     = !var.deletion_protection
  apply_immediately       = true

  # Optional: enables clean teardown of demo snapshots when deletion_protection = false
  final_snapshot_identifier = var.deletion_protection ? "${var.name_prefix}-final-snapshot" : null

  tags = {
    Name = "${var.name_prefix}-postgres"
  }
}

# Store DB connection metadata & password as JSON in Secrets Manager
resource "aws_secretsmanager_secret" "db_credentials" {
  name                    = "${var.name_prefix}/db-credentials"
  description             = "RDS PostgreSQL credentials for TicketDesk backend"
  recovery_window_in_days = var.deletion_protection ? 7 : 0 # 0 allows immediate clean destroy in dev/demo
}

resource "aws_secretsmanager_secret_version" "db_credentials" {
  secret_id = aws_secretsmanager_secret.db_credentials.id
  secret_string = jsonencode({
    username = var.db_username
    password = random_password.db_master.result
    host     = aws_db_instance.postgres.address
    port     = aws_db_instance.postgres.port
    dbname   = var.db_name
    url      = "jdbc:postgresql://${aws_db_instance.postgres.address}:${aws_db_instance.postgres.port}/${var.db_name}"
  })
}

# Non-secret application configuration in AWS SSM Parameter Store
resource "aws_ssm_parameter" "aws_region" {
  name  = "${var.ssm_param_prefix}/aws_region"
  type  = "String"
  value = var.aws_region
}

resource "aws_ssm_parameter" "s3_attachments_bucket" {
  name  = "${var.ssm_param_prefix}/s3_attachments_bucket"
  type  = "String"
  value = var.attachments_bucket_id
}

resource "aws_ssm_parameter" "uploads_prefix" {
  name  = "${var.ssm_param_prefix}/uploads_prefix"
  type  = "String"
  value = "uploads/"
}

resource "aws_ssm_parameter" "thumbnails_prefix" {
  name  = "${var.ssm_param_prefix}/thumbnails_prefix"
  type  = "String"
  value = "thumbnails/"
}

output "db_instance_id" { value = aws_db_instance.postgres.identifier }
output "db_endpoint" { value = aws_db_instance.postgres.address }
output "db_port" { value = aws_db_instance.postgres.port }
output "db_secret_arn" { value = aws_secretsmanager_secret.db_credentials.arn }
output "ssm_param_prefix" { value = var.ssm_param_prefix }
