# Project TicketDesk — IT Support Ticket Tracker (AWS Production Reference)

A complete, production-ready IT support ticket tracker built as a clean monorepo with **Spring Boot 3 (Java 17)**, **React (Vite)**, **Python 3.12 + Pillow AWS Lambda**, **modular Terraform IaC**, **GitHub Actions CI/CD (OIDC + Gitleaks + SHA-tagged ECR)**, and **automated post-deployment smoke tests**.

---

## Architecture Overview

```text
Browser (HTTPS)
   │
   ▼
Amazon CloudFront (OAC + SPA Rewrite Function)
   ├── /*       ──▶ Private S3 Bucket (React Vite /dist)
   └── /api/*   ──▶ Application Load Balancer (Public Subnets, HTTP :80)
                        │
                        ▼
                    ECS Fargate Service (Private Subnets, Non-Root JRE 17)
                        ├── RDS PostgreSQL 16 (Private Subnets, KMS Encrypted)
                        ├── AWS Secrets Manager (DB Credentials)
                        ├── AWS SSM Parameter Store (Non-Secret App Config)
                        └── S3 Presigned PUT/GET ──▶ Private Attachments S3 Bucket
                                                         │
                                              S3 ObjectCreated (uploads/*)
                                                         ▼
                                            AWS Lambda (Python 3.12 + Pillow)
                                             └── Writes PNG thumbnail to thumbnails/*
```

Observability:
- CloudWatch Log Groups with finite retention (`log_retention_days = 14` by default)
- CloudWatch Dashboard (ALB request count, 4xx/5xx errors, latency, ECS CPU/memory, RDS connections & CPU)
- 3 CloudWatch Alarms wired to SNS: (1) ALB target 5xx errors, (2) Unhealthy targets, (3) High RDS CPU

---

## Monorepo Layout

| Path | Description |
| --- | --- |
| `/backend` | Java 17 + Spring Boot 3.3.5 REST API, Flyway migrations, AWS SDK v2, JUnit 5 + Mockito tests, multi-stage non-root `Dockerfile` |
| `/frontend` | React 18 + Vite 5 SPA calling relative `/api/*` endpoints, building to `dist/` |
| `/lambda-thumbnail` | Python 3.12 + Pillow S3-triggered thumbnail generator with Linux packaging scripts (`package.sh` / `package.ps1`) and unit tests |
| `/terraform` | Modular IaC (`networking`, `storage`, `lambda`, `data`, `compute`, `cdn`, `observability`) + `/terraform/bootstrap` |
| `/.github/workflows/deploy.yml` | CI/CD pipeline: `gitleaks` -> `mvn test` -> SHA-tagged Docker build/push -> ECS deploy -> S3 sync & CloudFront invalidation -> smoke test |
| `/tests/smoke` | Post-deployment smoke tests (`smoke-test.sh` and `smoke-test.ps1`) |

---

## Prerequisites

- AWS account + AWS CLI v2 configured (`aws configure`)
- Terraform `>= 1.6.0`
- Docker Desktop / Engine
- Java 17 + Maven 3.9+
- Node.js 20+ & npm
- Python 3.12+ (with `pip` and `zip` on Linux/macOS)

---

## Step-by-Step Zero-to-Deployed Guide

### 1. Bootstrap Remote Terraform State (One Time)

Creates the encrypted, versioned S3 state bucket and DynamoDB lock table:

```bash
cd terraform/bootstrap
terraform init
terraform apply \
  -var="aws_region=us-east-1" \
  -var="state_bucket_name=tkt-hr-tfstate-<YOUR_ACCOUNT_ID>" \
  -var="lock_table_name=tkt-hr-tflock" \
  -var="owner=<your-name>" \
  -var="cost_center=CC-1001"
cd ../..
```

Save the outputs `state_bucket_name` and `lock_table_name`.

---

### 2. Package the Thumbnail Lambda Function

**Linux / macOS:**
```bash
chmod +x lambda-thumbnail/package.sh
./lambda-thumbnail/package.sh
```

**Windows (PowerShell):**
```powershell
.\lambda-thumbnail\package.ps1
```

Both produce `terraform/lambda_thumbnail.zip` with Linux x86_64 `manylinux` Pillow wheels ready for AWS Lambda Python 3.12.

---

### 3. Build & Run Tests Locally

**Backend:**
```bash
cd backend
mvn test
cd ..
```

**Frontend:**
```bash
cd frontend
npm install
npm run build
cd ..
```

**Lambda:**
```bash
cd lambda-thumbnail
python -m unittest test_handler.py
cd ..
```

---

### 4. Configure & Apply Infrastructure (`/terraform`)

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your prefix, owner, cost_center, alarm_email,
# github_repo (e.g. "your-org/ticketdesk"), and current git commit SHA:
git rev-parse HEAD
```

Initialize with the bootstrapped remote backend:

```bash
terraform init \
  -backend-config="bucket=tkt-hr-tfstate-<YOUR_ACCOUNT_ID>" \
  -backend-config="key=ticketdesk/terraform.tfstate" \
  -backend-config="region=us-east-1" \
  -backend-config="dynamodb_table=tkt-hr-tflock" \
  -backend-config="encrypt=true"
```

Create the ECR repo first (or run full `apply` after pushing the first image):

```bash
# Option A: Create ECR first so the initial container_image_tag exists when ECS starts
terraform apply -target=module.compute.aws_ecr_repository.backend

ECR_URL="$(terraform output -raw ecr_repository_url)"
SHA="$(git rev-parse HEAD)"

aws ecr get-login-password --region us-east-1 | \
  docker login --username AWS --password-stdin "${ECR_URL%/*}"

docker build -t "${ECR_URL}:${SHA}" ../backend
docker push "${ECR_URL}:${SHA}"

# Now apply the complete stack using that exact git SHA
terraform apply -var="container_image_tag=${SHA}"
```

Save all outputs (`terraform output`).

---

### 5. Deploy Frontend & Run Smoke Tests

```bash
FRONTEND_BUCKET="$(terraform -chdir=terraform output -raw frontend_bucket_name)"
CF_DIST_ID="$(terraform -chdir=terraform output -raw cloudfront_distribution_id)"
CF_URL="$(terraform -chdir=terraform output -raw cloudfront_url)"

aws s3 sync frontend/dist/ "s3://${FRONTEND_BUCKET}/" --delete
aws cloudfront create-invalidation --distribution-id "${CF_DIST_ID}" --paths "/*"

# Run post-deployment smoke tests
bash tests/smoke/smoke-test.sh "${CF_URL}"
# Or on Windows PowerShell:
# .\tests\smoke\smoke-test.ps1 -BaseUrl $CF_URL
```

---

### 6. Configure Automated CI/CD (GitHub Actions)

In GitHub: **Settings → Secrets and variables → Actions → Variables**, add:

| Variable | Terraform Output |
| --- | --- |
| `AWS_REGION` | Your `aws_region` (e.g., `us-east-1`) |
| `AWS_DEPLOY_ROLE_ARN` | `github_deploy_role_arn` |
| `ECR_REPOSITORY_URL` | `ecr_repository_url` |
| `ECS_CLUSTER_NAME` | `ecs_cluster_name` |
| `ECS_SERVICE_NAME` | `ecs_service_name` |
| `ECS_TASK_FAMILY` | `ecs_task_family` |
| `FRONTEND_BUCKET_NAME` | `frontend_bucket_name` |
| `CLOUDFRONT_DISTRIBUTION_ID` | `cloudfront_distribution_id` |
| `CLOUDFRONT_URL` | `cloudfront_url` |

Every push to `main` automatically runs:
1. Gitleaks secret scanning (blocks deploy on any finding)
2. Backend JUnit 5 + Mockito tests (`mvn -B test`) & Lambda unit tests
3. Multi-stage Docker build tagged with `${{ github.sha }}` (never `latest`)
4. Push to ECR + ECS Fargate rolling deployment (with circuit breaker rollback)
5. React Vite build + S3 sync + CloudFront invalidation
6. Post-deployment smoke tests against the live CloudFront URL

---

## REST API Reference (`/api/...`)

| Method | Endpoint | Purpose |
| --- | --- | --- |
| `GET` | `/api/health` | Returns HTTP 200 `{ status: "UP", database: "UP" }` for ALB health checks |
| `GET` | `/api/dashboard` | Ticket counts grouped by `status` and `priority` |
| `POST` | `/api/tickets` | Create ticket (`title`, `description`, `category`, `priority`) |
| `GET` | `/api/tickets?status=&priority=&category=` | List & filter tickets |
| `GET` | `/api/tickets/{id}` | Ticket detail with threaded comments & attachment/thumbnail presigned URLs |
| `PATCH` | `/api/tickets/{id}/status` | Update status (`OPEN`, `IN_PROGRESS`, `RESOLVED`, `CLOSED`) |
| `POST` | `/api/tickets/{id}/comments` | Add comment (supports `parentCommentId` for replies) |
| `POST` | `/api/tickets/{id}/attachments/presign` | Save attachment metadata & return S3 presigned `PUT` URL |

---

## Clean Teardown (`terraform destroy`)

To leave **zero billable resources behind** after demo day:

```bash
cd terraform
terraform destroy
```

Because dev defaults set `force_destroy = true`, `deletion_protection = false`, `skip_final_snapshot = true`, and Secrets Manager `recovery_window_in_days = 0`, S3 buckets, ECR images, RDS, ECS, ALB, NAT Gateway, CloudFront, Lambda, CloudWatch resources, and secrets are all cleanly removed.

To also delete the remote state backend afterwards:
```bash
cd bootstrap
terraform destroy
```

---

## Security & Readiness Highlights

- **Zero hardcoded secrets** anywhere in code, config, tests, or Terraform.
- **No wildcard IAM** (`"Action": "*"` on `"Resource": "*"` never appears).
- **Private data & compute tiers:** ECS Fargate and RDS PostgreSQL sit in private subnets with `publicly_accessible = false` and `assign_public_ip = false`.
- **Non-root minimal container:** Multi-stage `Dockerfile` copies only the built JAR onto `eclipse-temurin:17-jre-alpine` running as UID `10001`.
- **Graceful shutdown:** `server.shutdown=graceful` with `stopTimeout = 30` and ALB `deregistration_delay = 20`.
- **Immutable image tags:** ECR enforces `IMMUTABLE` tags and CI deploys strictly by `${{ github.sha }}`.
- **SPA-safe CloudFront routing:** CloudFront Function rewrites non-file SPA routes to `/index.html` while keeping `/api/*` errors untouched.
