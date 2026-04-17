# Phase 1: Preparation

Prepare the execution environment (jumpbox / EC2) and build all Platform container images.

## Prerequisites

- An EC2 instance (Amazon Linux 2023 recommended, t3.medium+) or local machine with internet access
- AWS credentials configured (IAM user or role with ECR, STS permissions)

## Steps

### 1. Setup Environment

Install all required tools on the execution machine:

```bash
./scripts/setup-environment.sh
```

This installs: terraform, aws-cli, kubectl, helm, docker+buildx, node 22, python 3.11, jq.

> For China regions, kubectl and helm use CloudFront mirrors automatically.

### 2. Configure AWS Credentials

```bash
aws configure
# Or export: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_DEFAULT_REGION
```

### 3. Build & Push Platform Images to ECR

```bash
# China region
./scripts/build-and-push.sh --region cn-northwest-1 --name openclaw-prod --profile zhy

# Global region
./scripts/build-and-push.sh --region us-west-2 --name openclaw-prod
```

This builds and pushes 3 images:
| Image | Source |
|-------|--------|
| `openclaw-saas-platform:v0.9.58` | `platform/Dockerfile` (multi-stage: Node 22 + Python 3.11) |
| `openclaw-saas-metrics-exporter:v0.3.1` | `platform/metrics-exporter/Dockerfile` |
| `openclaw-saas-billing-consumer:v0.1.1` | `platform/billing/Dockerfile` |

All images built with `--platform linux/arm64` for Graviton nodes.

### 4. Mirror Upstream Images (China region only)

```bash
cd ../phase2-eks-infra/
./scripts/build-and-mirror.sh --region cn-northwest-1 --name openclaw-prod --profile zhy --mirror
# Or: ./scripts/china-image-mirror.sh
```

### 5. Validate

```bash
cd ../phase1-preparation/
./scripts/validate-preparation.sh --region cn-northwest-1 --name openclaw-prod --profile zhy
```

Checks: tool versions, AWS credentials, docker buildx, ECR images exist.

## Platform Source Code

The `platform/` directory contains the source code copied from `openclaw-saas-gcr/platform/` (cn branch):

- `api/` - FastAPI backend (auth, tenants, agents, channels, usage, billing, dashboard)
- `web-console/` - React 19 + Vite 7 frontend (served at `/console/`)
- `billing/` - SQS consumer for usage aggregation
- `metrics-exporter/` - Agent pod sidecar for prometheus metrics collection

## Next Step

Proceed to [Phase 2: EKS Infrastructure](../phase2-eks-infra/).
