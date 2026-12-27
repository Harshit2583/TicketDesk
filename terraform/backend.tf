# =============================================================================
# Remote State Backend (S3 + DynamoDB Locking)
# =============================================================================
# Terraform does not allow variables inside the `backend "s3"` block.
# Pass the bootstrapped bucket, key, region, and lock table at init time:
#
#   terraform init \
#     -backend-config="bucket=<STATE_BUCKET_NAME>" \
#     -backend-config="key=ticketdesk/terraform.tfstate" \
#     -backend-config="region=<AWS_REGION>" \
#     -backend-config="dynamodb_table=<LOCK_TABLE_NAME>" \
#     -backend-config="encrypt=true"
#
# See /terraform/bootstrap/main.tf and README.md for one-time bootstrap steps.
# =============================================================================
terraform {
  backend "s3" {
    encrypt = true
  }
}
