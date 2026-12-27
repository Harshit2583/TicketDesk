# =============================================================================
# Terraform & Provider Version Constraints
# =============================================================================
# Pinning major/minor versions prevents unexpected breaking changes during
# `terraform init` on teammates' laptops or in CI/CD.
# =============================================================================
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.70"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}
