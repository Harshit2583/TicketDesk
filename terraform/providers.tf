# =============================================================================
# AWS Provider with Mandatory Default Tags
# =============================================================================
# Using `default_tags` guarantees that EVERY taggable AWS resource created by
# this Terraform stack automatically inherits Project, Owner, Environment,
# and CostCenter without duplicating tags on each block.
# =============================================================================
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}
