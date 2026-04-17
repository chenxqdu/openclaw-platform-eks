#!/usr/bin/env bash
set -euo pipefail

###############################################################################
# deploy-platform.sh - Deploy the OpenClaw SaaS Platform to EKS
###############################################################################

# --- Color output helpers ---------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

info()    { echo -e "${BLUE}[INFO]${NC}    $*"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}    $*"; }
error()   { echo -e "${RED}[ERROR]${NC}   $*"; }

# --- Parse arguments --------------------------------------------------------
SKIP_SECRET=false
SKIP_INGRESS=false
PHASE2_DIR=""
PHASE3_DIR=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-secret)  SKIP_SECRET=true; shift ;;
    --skip-ingress) SKIP_INGRESS=true; shift ;;
    --phase2-dir)   PHASE2_DIR="$2"; shift 2 ;;
    --phase3-dir)   PHASE3_DIR="$2"; shift 2 ;;
    *)
      error "Unknown argument: $1"
      echo "Usage: $0 [--skip-secret] [--skip-ingress] [--phase2-dir DIR] [--phase3-dir DIR]"
      exit 1
      ;;
  esac
done

# --- Resolve paths ----------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

PROJECT_ROOT="$(cd "${BASE_DIR}/.." && pwd)"
PHASE2_DIR="${PHASE2_DIR:-${PROJECT_ROOT}/phase2-eks-infra}"
PHASE3_DIR="${PHASE3_DIR:-${PROJECT_ROOT}/phase3-platform-infra}"

MANIFESTS_DIR="${BASE_DIR}/manifests"
CONFIG_DIR="${BASE_DIR}/config"

info "Base directory:   ${BASE_DIR}"
info "Phase2 directory: ${PHASE2_DIR}"
info "Phase3 directory: ${PHASE3_DIR}"

# --- Read Terraform outputs -------------------------------------------------
info "Reading Terraform outputs from phase2..."
CLUSTER_NAME="$(terraform -chdir="${PHASE2_DIR}/terraform" output -raw cluster_name)"
info "Cluster: ${CLUSTER_NAME}"

info "Reading Terraform outputs from phase3..."
RDS_ENDPOINT="$(terraform -chdir="${PHASE3_DIR}/terraform" output -raw rds_endpoint)"
RDS_SECRET_ARN="$(terraform -chdir="${PHASE3_DIR}/terraform" output -raw rds_secret_arn)"
SQS_QUEUE_URL="$(terraform -chdir="${PHASE3_DIR}/terraform" output -raw sqs_queue_url)"
ECR_REGISTRY="$(terraform -chdir="${PHASE3_DIR}/terraform" output -raw ecr_registry)"
PLATFORM_ROLE_ARN="$(terraform -chdir="${PHASE3_DIR}/terraform" output -raw platform_role_arn)"
RDS_DB_NAME="$(terraform -chdir="${PHASE3_DIR}/terraform" output -raw rds_db_name)"

info "RDS endpoint:  ${RDS_ENDPOINT}"
info "ECR registry:  ${ECR_REGISTRY}"
info "SQS queue URL: ${SQS_QUEUE_URL}"

# --- Derive AWS metadata from ECR registry ----------------------------------
# ECR registry format: <account_id>.dkr.ecr.<region>.amazonaws.com
#                   or: <account_id>.dkr.ecr.<region>.amazonaws.com.cn
AWS_ACCOUNT_ID="$(echo "${ECR_REGISTRY}" | cut -d'.' -f1)"
AWS_REGION="$(echo "${ECR_REGISTRY}" | cut -d'.' -f4)"

if echo "${ECR_REGISTRY}" | grep -q '\.cn$'; then
  AWS_PARTITION="aws-cn"
else
  AWS_PARTITION="aws"
fi

info "AWS Account:   ${AWS_ACCOUNT_ID}"
info "AWS Region:    ${AWS_REGION}"
info "AWS Partition: ${AWS_PARTITION}"

# --- Load user config -------------------------------------------------------
ENV_FILE="${CONFIG_DIR}/.env"
if [[ ! -f "${ENV_FILE}" ]]; then
  error "Config file not found: ${ENV_FILE}"
  error "Copy config/.env.example to config/.env and fill in required values."
  exit 1
fi

info "Loading config from ${ENV_FILE}..."
# shellcheck disable=SC1090
source "${ENV_FILE}"

# --- Retrieve RDS password from Secrets Manager -----------------------------
info "Retrieving RDS password from Secrets Manager..."
DB_PASSWORD="$(aws secretsmanager get-secret-value \
  --secret-id "${RDS_SECRET_ARN}" \
  --region "${AWS_REGION}" \
  --query SecretString \
  --output text)"

# --- Construct DATABASE_URL -------------------------------------------------
DATABASE_URL="postgresql+asyncpg://openclaw:${DB_PASSWORD}@${RDS_ENDPOINT}/${RDS_DB_NAME}"

# --- Export all env vars for envsubst ---------------------------------------
export DATABASE_URL
export SQS_QUEUE_URL
export ECR_REGISTRY
export AWS_REGION
export AWS_PARTITION
export AWS_ACCOUNT_ID
if [[ -z "${JWT_SECRET:-}" ]]; then
  JWT_SECRET="$(openssl rand -hex 32)"
  echo "JWT_SECRET=${JWT_SECRET}" >> "${ENV_FILE}"
  info "JWT_SECRET not set — auto-generated and saved to .env"
fi
export JWT_SECRET
export ADMIN_EMAIL="${ADMIN_EMAIL:-admin@example.com}"
export ADMIN_PASSWORD="${ADMIN_PASSWORD:-changeme}"
export AVAILABLE_CHANNELS="${AVAILABLE_CHANNELS:-}"
export DEFAULT_AGENT_IMAGE="${DEFAULT_AGENT_IMAGE:-openclaw/openclaw}"
export DEFAULT_AGENT_IMAGE_TAG="${DEFAULT_AGENT_IMAGE_TAG:-latest}"
export METRICS_EXPORTER_REPO="${METRICS_EXPORTER_REPO:-openclaw-saas-metrics-exporter}"
export METRICS_EXPORTER_TAG="${METRICS_EXPORTER_TAG:-v0.3.1}"
export BILLING_CONSUMER_REPO="${BILLING_CONSUMER_REPO:-openclaw-saas-billing-consumer}"
export BILLING_CONSUMER_TAG="${BILLING_CONSUMER_TAG:-v0.1.1}"
export PLATFORM_VERSION="${PLATFORM_VERSION:-v0.9.58}"
export LOG_LEVEL="${LOG_LEVEL:-INFO}"

# --- Deploy: Namespace ------------------------------------------------------
info "Applying namespace..."
kubectl apply -f "${MANIFESTS_DIR}/namespace.yaml"

# --- Deploy: Secret ---------------------------------------------------------
if [[ "${SKIP_SECRET}" == "false" ]]; then
  info "Applying platform secret..."
  envsubst < "${CONFIG_DIR}/platform-secret.yaml.tpl" | kubectl apply -f -
else
  warn "Skipping secret creation (--skip-secret)"
fi

# --- Deploy: RBAC -----------------------------------------------------------
info "Applying RBAC (ServiceAccount, ClusterRole, ClusterRoleBinding)..."
kubectl apply -f "${MANIFESTS_DIR}/platform-api/rbac.yaml"

# --- Deploy: Platform API Deployment ----------------------------------------
info "Applying platform-api deployment..."
sed \
  -e "s|REPLACE_ECR_REGISTRY|${ECR_REGISTRY}|g" \
  -e "s|REPLACE_VERSION|${PLATFORM_VERSION}|g" \
  "${MANIFESTS_DIR}/platform-api/deployment.yaml" | kubectl apply -f -

# --- Deploy: Platform API Service -------------------------------------------
info "Applying platform-api service..."
kubectl apply -f "${MANIFESTS_DIR}/platform-api/service.yaml"

# --- Deploy: Ingress --------------------------------------------------------
if [[ "${SKIP_INGRESS}" == "false" ]]; then
  info "Applying platform-api ingress..."
  kubectl apply -f "${MANIFESTS_DIR}/platform-api/ingress.yaml"
else
  warn "Skipping ingress creation (--skip-ingress)"
fi

# --- Deploy: Billing Consumer -----------------------------------------------
info "Applying billing-consumer deployment..."
BILLING_VERSION="${BILLING_CONSUMER_TAG}"
sed \
  -e "s|REPLACE_ECR_REGISTRY|${ECR_REGISTRY}|g" \
  -e "s|REPLACE_BILLING_VERSION|${BILLING_VERSION}|g" \
  "${MANIFESTS_DIR}/billing-consumer/deployment.yaml" | kubectl apply -f -

# --- Wait for rollouts ------------------------------------------------------
info "Waiting for platform-api rollout..."
kubectl rollout status deployment/platform-api -n openclaw-platform --timeout=120s
success "platform-api is ready."

info "Waiting for billing-consumer rollout..."
kubectl rollout status deployment/billing-consumer -n openclaw-platform --timeout=120s
success "billing-consumer is ready."

# --- Print access info ------------------------------------------------------
echo ""
success "============================================="
success "  OpenClaw Platform deployed successfully!"
success "============================================="
echo ""
info "Cluster:    ${CLUSTER_NAME}"
info "Namespace:  openclaw-platform"
info "ECR:        ${ECR_REGISTRY}"
echo ""
info "To access the platform API locally:"
echo "  kubectl port-forward svc/platform-api -n openclaw-platform 8000:80"
echo "  curl http://localhost:8000/health"
echo ""

if [[ "${SKIP_INGRESS}" == "false" ]]; then
  info "To get the ALB URL:"
  echo "  kubectl get ingress platform-api -n openclaw-platform -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'"
  echo ""
fi
