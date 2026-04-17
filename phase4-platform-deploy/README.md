# Phase 4: Platform & UI Deployment

Deploy the OpenClaw SaaS Platform (API + Web Console + Billing Consumer) to EKS.

## Prerequisites

- Phase 2 (EKS cluster) deployed and kubectl configured
- Phase 3 (RDS, SQS, IAM) deployed
- Platform images pushed to ECR (Phase 1)

## Steps

### 1. Configure

```bash
cp config/.env.example config/.env
```

Edit `config/.env` and set:
- `ADMIN_EMAIL` - admin login email
- `ADMIN_PASSWORD` - admin password
- `JWT_SECRET` - generate with `openssl rand -hex 32`
- `AVAILABLE_CHANNELS` - `feishu,wecom` for China, leave empty for global

Other values (DATABASE_URL, SQS_QUEUE_URL, ECR_REGISTRY, etc.) are auto-populated from Terraform outputs.

### 2. Deploy

```bash
./scripts/deploy-platform.sh
```

The script will:
1. Read Terraform outputs from Phase 2 (cluster_name) and Phase 3 (RDS, SQS, ECR, IAM)
2. Retrieve RDS password from AWS Secrets Manager
3. Create `openclaw-platform` namespace
4. Create K8s Secret with all environment variables
5. Apply RBAC (ServiceAccount, ClusterRole, ClusterRoleBinding)
6. Deploy Platform API (Deployment + Service + Ingress)
7. Deploy Billing Consumer
8. Wait for rollouts and print access info

Options:
- `--skip-secret` - don't recreate the K8s Secret
- `--skip-ingress` - don't apply ALB Ingress
- `--phase2-dir DIR` - custom path to phase2 directory
- `--phase3-dir DIR` - custom path to phase3 directory

### 3. Validate

```bash
./scripts/validate-platform.sh
```

Checks: namespace, deployments, secret, service account, health endpoint, web console.

### 4. Access

```bash
# Port-forward for local access
kubectl port-forward svc/platform-api -n openclaw-platform 8000:80

# API health check
curl http://localhost:8000/health

# Web Console
open http://localhost:8000/console/

# ALB URL (if ingress enabled)
kubectl get ingress platform-api -n openclaw-platform -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

## Deploy OpenClaw Instances

After the platform is running, deploy OpenClaw agent instances:

```bash
# Edit the example to set your Bedrock role ARN
export ROLE_ARN=$(terraform -chdir=../phase2-eks-infra/terraform output -raw bedrock_role_arn)
sed "s|REPLACE_WITH_BEDROCK_ROLE_ARN|${ROLE_ARN}|" manifests/examples/openclaw-bedrock-instance.yaml | kubectl apply -f -

# China region (with ECR registry override)
export ECR=$(terraform -chdir=../phase3-platform-infra/terraform output -raw ecr_registry)
sed "s|REPLACE_ECR_REGISTRY|${ECR}|" manifests/examples/openclaw-china-instance.yaml | kubectl apply -f -
```

## Update Platform

To update the Platform API image:

```bash
./scripts/update-platform.sh --component platform --version v0.9.59
```

Components: `platform`, `metrics-exporter`, `billing-consumer`.

## Manifests

| File | Description |
|------|-------------|
| `namespace.yaml` | `openclaw-platform` namespace |
| `platform-api/deployment.yaml` | Platform API (uvicorn, port 8000, health /health) |
| `platform-api/service.yaml` | ClusterIP Service (80 -> 8000) |
| `platform-api/ingress.yaml` | ALB Ingress (internet-facing) |
| `platform-api/rbac.yaml` | ServiceAccount + ClusterRole + Binding |
| `billing-consumer/deployment.yaml` | SQS consumer for usage aggregation |
| `platform-resources/storageclass.yaml` | gp3 StorageClass (backup) |
| `examples/openclaw-bedrock-instance.yaml` | OpenClaw instance with Bedrock |
| `examples/openclaw-china-instance.yaml` | OpenClaw instance with China ECR |
