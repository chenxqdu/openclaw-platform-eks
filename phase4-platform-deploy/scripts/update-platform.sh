#!/usr/bin/env bash
set -euo pipefail

###############################################################################
# update-platform.sh - Quick image update for OpenClaw Platform components
###############################################################################

# --- Color output helpers ---------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info()    { echo -e "${BLUE}[INFO]${NC}    $*"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}    $*"; }
error()   { echo -e "${RED}[ERROR]${NC}   $*"; }

# --- Parse arguments --------------------------------------------------------
COMPONENT="platform"
PHASE3_DIR=""
VERSION=""

usage() {
  echo "Usage: $0 [--component platform|metrics-exporter|billing-consumer] [--version VERSION] [--phase3-dir DIR]"
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --component)  COMPONENT="$2"; shift 2 ;;
    --version)    VERSION="$2"; shift 2 ;;
    --phase3-dir) PHASE3_DIR="$2"; shift 2 ;;
    -h|--help)    usage ;;
    *)            error "Unknown argument: $1"; usage ;;
  esac
done

# --- Resolve paths ----------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
CONFIG_DIR="${BASE_DIR}/config"

PHASE3_DIR="${PHASE3_DIR:-$(cd "${BASE_DIR}/../../phase3-platform-infra" 2>/dev/null && pwd || echo "${BASE_DIR}/../../phase3-platform-infra")}"

# --- Load user config for version defaults ----------------------------------
ENV_FILE="${CONFIG_DIR}/.env"
if [[ -f "${ENV_FILE}" ]]; then
  # shellcheck disable=SC1090
  source "${ENV_FILE}"
fi

# --- Read Terraform outputs -------------------------------------------------
info "Reading ECR registry from phase3 Terraform outputs..."
ECR_REGISTRY="$(terraform -chdir="${PHASE3_DIR}" output -raw ecr_registry)"
info "ECR registry: ${ECR_REGISTRY}"

# --- Determine image and deployment -----------------------------------------
case "${COMPONENT}" in
  platform)
    DEPLOYMENT_NAME="platform-api"
    CONTAINER_NAME="platform-api"
    IMAGE_REPO="openclaw-saas-platform"
    VERSION="${VERSION:-${PLATFORM_VERSION:-v0.9.58}}"
    ;;
  metrics-exporter)
    DEPLOYMENT_NAME="platform-api"
    CONTAINER_NAME="metrics-exporter"
    IMAGE_REPO="${METRICS_EXPORTER_REPO:-openclaw-saas-metrics-exporter}"
    VERSION="${VERSION:-${METRICS_EXPORTER_TAG:-v0.3.1}}"
    ;;
  billing-consumer)
    DEPLOYMENT_NAME="billing-consumer"
    CONTAINER_NAME="billing-consumer"
    IMAGE_REPO="${BILLING_CONSUMER_REPO:-openclaw-saas-billing-consumer}"
    VERSION="${VERSION:-${BILLING_CONSUMER_TAG:-v0.1.1}}"
    ;;
  *)
    error "Unknown component: ${COMPONENT}"
    error "Valid components: platform, metrics-exporter, billing-consumer"
    exit 1
    ;;
esac

FULL_IMAGE="${ECR_REGISTRY}/${IMAGE_REPO}:${VERSION}"

info "Component:  ${COMPONENT}"
info "Deployment: ${DEPLOYMENT_NAME}"
info "Container:  ${CONTAINER_NAME}"
info "Image:      ${FULL_IMAGE}"

# --- Update the image -------------------------------------------------------
info "Updating image for deployment/${DEPLOYMENT_NAME}..."
kubectl set image "deployment/${DEPLOYMENT_NAME}" \
  "${CONTAINER_NAME}=${FULL_IMAGE}" \
  -n openclaw-platform

# --- Wait for rollout -------------------------------------------------------
info "Waiting for rollout to complete..."
kubectl rollout status "deployment/${DEPLOYMENT_NAME}" -n openclaw-platform --timeout=120s

success "Successfully updated ${COMPONENT} to ${VERSION}"
