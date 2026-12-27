# =============================================================================
# Computed Locals & Mandatory Governance Tags
# =============================================================================
data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.prefix}-${var.environment}"
  account_id  = data.aws_caller_identity.current.account_id

  # Mandatory tags applied automatically to every resource via provider default_tags
  # and passed explicitly to modules for clarity and compliance auditing.
  common_tags = {
    Project     = var.project
    Owner       = var.owner
    Environment = var.environment
    CostCenter  = var.cost_center
  }

  ssm_param_prefix = "/${local.name_prefix}/app"
}
