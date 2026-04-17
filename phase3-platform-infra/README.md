# Phase 3: Platform Infrastructure

Deploy Platform-specific AWS managed services using an independent Terraform project.

This phase reads Phase 2's Terraform state to get VPC and EKS cluster information, then creates:

| Resource | Module | Description |
|----------|--------|-------------|
| RDS PostgreSQL 16 | `modules/rds` | db.t4g.medium, gp3 encrypted, 50-200GB auto-scaling, Secrets Manager |
| SQS Queue + DLQ | `modules/sqs` | Usage events queue (300s visibility, 4d retention) + dead letter queue |
| S3 Bucket (optional) | `modules/s3` | Backup bucket with versioning, Glacier lifecycle |
| IAM Role + Pod Identity | `modules/platform-iam` | Platform API role with SQS/ECR/SM/CW access |

## Prerequisites

- Phase 2 (`phase2-eks-infra/`) deployed and `terraform.tfstate` available
- `terraform` and `aws` CLI installed

## Steps

### 1. Configure

```bash
cd terraform/
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars: set name, region (must match phase2)
```

### 2. Deploy

```bash
# Option A: Use the script
cd ..
./scripts/deploy.sh

# Option B: Manual
cd terraform/
terraform init
terraform apply
```

### 3. Validate

```bash
./scripts/validate.sh
```

Checks: RDS endpoint, SQS queue, IAM role, Pod Identity association.

## Key Outputs

```bash
terraform output
```

| Output | Description | Used By |
|--------|-------------|---------|
| `rds_endpoint` | PostgreSQL host:port | Phase 4 DATABASE_URL |
| `rds_secret_arn` | Secrets Manager ARN for DB password | Phase 4 deploy script |
| `sqs_queue_url` | SQS usage events queue URL | Phase 4 SQS_QUEUE_URL |
| `ecr_registry` | ECR registry URL | Phase 4 image references |
| `platform_role_arn` | IAM role for Pod Identity | Phase 4 ServiceAccount binding |

## Architecture

```
Phase 2 State ──(terraform_remote_state)──> Phase 3
  vpc_id                                      ├── RDS (in private subnets)
  cluster_name                                ├── SQS (usage events)
                                              ├── S3 (backup, optional)
                                              └── IAM + Pod Identity Association
```

Phase 3 has its own Terraform state, independent of Phase 2. They can be deployed/destroyed separately.

## Next Step

Proceed to [Phase 4: Platform Deployment](../phase4-platform-deploy/).
