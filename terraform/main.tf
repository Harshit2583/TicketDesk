# =============================================================================
# Root Module — Project TicketDesk AWS Infrastructure
# =============================================================================
# Wires together all cohesive Terraform modules with zero circular dependencies:
#   networking -> storage -> lambda -> data -> compute -> cdn -> observability
# Plus an optional GitHub Actions OIDC deploy role when `var.github_repo` is set.
# =============================================================================

module "networking" {
  source             = "./modules/networking"
  name_prefix        = local.name_prefix
  vpc_cidr           = var.vpc_cidr
  container_port     = var.container_port
  single_nat_gateway = var.single_nat_gateway
}

module "storage" {
  source        = "./modules/storage"
  name_prefix   = local.name_prefix
  account_id    = local.account_id
  force_destroy = var.force_destroy
}

module "lambda" {
  source                = "./modules/lambda"
  name_prefix           = local.name_prefix
  aws_region            = var.aws_region
  account_id            = local.account_id
  attachments_bucket_id = module.storage.attachments_bucket_id
  attachments_bucket_arn = module.storage.attachments_bucket_arn
  lambda_zip_path       = var.lambda_zip_path
  thumbnail_max_size    = var.thumbnail_max_size
  log_retention_days    = var.log_retention_days
}

module "data" {
  source                  = "./modules/data"
  name_prefix             = local.name_prefix
  aws_region              = var.aws_region
  private_subnet_ids      = module.networking.private_subnet_ids
  rds_sg_id               = module.networking.rds_sg_id
  db_name                 = var.db_name
  db_username             = var.db_username
  db_instance_class       = var.db_instance_class
  db_allocated_storage    = var.db_allocated_storage
  db_engine_version       = var.db_engine_version
  backup_retention_period = var.backup_retention_period
  deletion_protection     = var.deletion_protection
  ssm_param_prefix        = local.ssm_param_prefix
  attachments_bucket_id   = module.storage.attachments_bucket_id
}

module "compute" {
  source                 = "./modules/compute"
  name_prefix            = local.name_prefix
  aws_region             = var.aws_region
  account_id             = local.account_id
  vpc_id                 = module.networking.vpc_id
  public_subnet_ids      = module.networking.public_subnet_ids
  private_subnet_ids     = module.networking.private_subnet_ids
  alb_sg_id              = module.networking.alb_sg_id
  ecs_sg_id              = module.networking.ecs_sg_id
  container_port         = var.container_port
  container_image_tag    = var.container_image_tag
  ecs_cpu                = var.ecs_cpu
  ecs_memory             = var.ecs_memory
  ecs_desired_count      = var.ecs_desired_count
  db_secret_arn          = module.data.db_secret_arn
  ssm_param_prefix       = module.data.ssm_param_prefix
  attachments_bucket_id  = module.storage.attachments_bucket_id
  attachments_bucket_arn = module.storage.attachments_bucket_arn
  log_retention_days     = var.log_retention_days
  deletion_protection    = var.deletion_protection
  force_destroy          = var.force_destroy
}

module "cdn" {
  source                 = "./modules/cdn"
  name_prefix            = local.name_prefix
  frontend_bucket_id     = module.storage.frontend_bucket_id
  frontend_bucket_arn    = module.storage.frontend_bucket_arn
  frontend_bucket_domain = module.storage.frontend_bucket_domain
  attachments_bucket_id  = module.storage.attachments_bucket_id
  alb_dns_name           = module.compute.alb_dns_name
  ssm_param_prefix       = module.data.ssm_param_prefix
}

module "observability" {
  source                  = "./modules/observability"
  name_prefix             = local.name_prefix
  aws_region              = var.aws_region
  alb_arn_suffix          = module.compute.alb_arn_suffix
  target_group_arn_suffix = module.compute.target_group_arn_suffix
  ecs_cluster_name        = module.compute.ecs_cluster_name
  ecs_service_name        = module.compute.ecs_service_name
  db_instance_id          = module.data.db_instance_id
  alarm_email             = var.alarm_email
  alb_5xx_threshold       = var.alb_5xx_threshold
  rds_cpu_threshold       = var.rds_cpu_threshold
}

# -----------------------------------------------------------------------------
# Optional: GitHub Actions OIDC Deploy Role (no long-lived AWS access keys!)
# -----------------------------------------------------------------------------
resource "aws_iam_openid_connect_provider" "github" {
  count           = var.github_repo != "" ? 1 : 0
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]
}

data "aws_iam_policy_document" "github_assume" {
  count = var.github_repo != "" ? 1 : 0
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github[0].arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repo}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  count              = var.github_repo != "" ? 1 : 0
  name               = "${local.name_prefix}-github-deploy-role"
  assume_role_policy = data.aws_iam_policy_document.github_assume[0].json
}

data "aws_iam_policy_document" "github_deploy_policy" {
  count = var.github_repo != "" ? 1 : 0

  statement {
    sid       = "EcrLogin"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "EcrPushAppRepo"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:CompleteLayerUpload",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
      "ecr:BatchGetImage"
    ]
    resources = ["arn:aws:ecr:${var.aws_region}:${local.account_id}:repository/${module.compute.ecr_repository_name}"]
  }

  statement {
    sid    = "EcsTaskDefinitionLifecycle"
    effect = "Allow"
    actions = [
      "ecs:DescribeTaskDefinition",
      "ecs:RegisterTaskDefinition"
    ]
    resources = ["*"]
  }

  statement {
    sid    = "EcsUpdateAppServiceOnly"
    effect = "Allow"
    actions = [
      "ecs:UpdateService",
      "ecs:DescribeServices"
    ]
    resources = [
      "arn:aws:ecs:${var.aws_region}:${local.account_id}:service/${module.compute.ecs_cluster_name}/${module.compute.ecs_service_name}"
    ]
  }

  statement {
    sid     = "PassEcsRolesOnly"
    effect  = "Allow"
    actions = ["iam:PassRole"]
    resources = [
      "arn:aws:iam::${local.account_id}:role/${local.name_prefix}-ecs-execution-role",
      "arn:aws:iam::${local.account_id}:role/${local.name_prefix}-ecs-task-role"
    ]
  }

  statement {
    sid    = "FrontendBucketSync"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:GetObject"
    ]
    resources = [
      module.storage.frontend_bucket_arn,
      "${module.storage.frontend_bucket_arn}/*"
    ]
  }

  statement {
    sid       = "InvalidateCloudFront"
    effect    = "Allow"
    actions   = ["cloudfront:CreateInvalidation"]
    resources = ["arn:aws:cloudfront::${local.account_id}:distribution/${module.cdn.cloudfront_distribution_id}"]
  }
}

resource "aws_iam_role_policy" "github_deploy" {
  count  = var.github_repo != "" ? 1 : 0
  name   = "${local.name_prefix}-github-deploy-policy"
  role   = aws_iam_role.github_deploy[0].id
  policy = data.aws_iam_policy_document.github_deploy_policy[0].json
}
