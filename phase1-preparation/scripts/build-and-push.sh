#!/usr/bin/env bash
# =============================================================================
# Build Platform Docker images and push to ECR
#
# Builds three images:
#   - openclaw-saas-platform:v{VERSION}
#   - openclaw-saas-metrics-exporter:v{VERSION}
#   - openclaw-saas-billing-consumer:v{VERSION}
#
# Usage:
#   # Global region
#   bash build-and-push.sh --region us-west-2 --name openclaw-eks
#
#   # China region
#   bash build-and-push.sh --region cn-northwest-1 --name openclaw-prod --profile zhy
#
#   # Custom platform (default: linux/arm64)
#   bash build-and-push.sh --region us-west-2 --name openclaw-eks --platform linux/amd64
#
#   # Skip build (just verify ECR login)
#   bash build-and-push.sh --region us-west-2 --name openclaw-eks --skip-build
#
# Flags:
#   --region      AWS region (default: us-west-2)
#   --name        Resource name prefix (default: openclaw-eks)
#   --profile     AWS CLI profile (required for China)
#   --skip-build  Skip Docker image build
#   --platform    Target platform (default: linux/arm64)
#
# Reference: eks/scripts/build-and-mirror.sh for ECR login/repo creation pattern
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
info()    { echo -e "${CYAN}[info]${NC}  $*"; }
success() { echo -e "${GREEN}[ok]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[warn]${NC}  $*"; }
error()   { echo -e "${RED}[error]${NC} $*"; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PHASE1_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PLATFORM_DIR="${PHASE1_DIR}/platform"

# ── Defaults ──────────────────────────────────────────────────────
REGION="us-west-2"
NAME="openclaw-eks"
AWS_PROFILE_ARG=""
SKIP_BUILD=false
PLATFORM="linux/arm64"

# ── Parse args ────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case $1 in
    --region)      REGION="$2"; shift 2 ;;
    --name)        NAME="$2"; shift 2 ;;
    --profile)     AWS_PROFILE_ARG="--profile $2"; export AWS_PROFILE="$2"; shift 2 ;;
    --skip-build)  SKIP_BUILD=true; shift ;;
    --platform)    PLATFORM="$2"; shift 2 ;;
    *)             error "Unknown flag: $1" ;;
  esac
done

# ── Detect China region ──────────────────────────────────────────
IS_CHINA=false
[[ "$REGION" == cn-* ]] && IS_CHINA=true

# ── Validate platform directory ──────────────────────────────────
[[ -d "$PLATFORM_DIR" ]] || error "Platform source not found at: $PLATFORM_DIR"
[[ -f "$PLATFORM_DIR/VERSION" ]] || error "VERSION file not found at: $PLATFORM_DIR/VERSION"
[[ -f "$PLATFORM_DIR/Dockerfile" ]] || error "Dockerfile not found at: $PLATFORM_DIR/Dockerfile"

# ── Read versions ────────────────────────────────────────────────
PLATFORM_VERSION="v$(cat "$PLATFORM_DIR/VERSION")"
METRICS_VERSION="v$(cat "$PLATFORM_DIR/metrics-exporter/VERSION")"
BILLING_VERSION="v$(cat "$PLATFORM_DIR/billing/VERSION")"

# ── Get AWS account ID ───────────────────────────────────────────
info "Getting AWS account ID..."
ACCOUNT_ID=$(aws sts get-caller-identity $AWS_PROFILE_ARG --query Account --output text --region "$REGION") \
  || error "Failed to get AWS account ID. Check credentials and region."

# ── Compute ECR host ─────────────────────────────────────────────
if $IS_CHINA; then
  ECR_HOST="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com.cn"
else
  ECR_HOST="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
fi

echo ""
echo "=============================================="
echo "  Build & Push Platform Images"
echo "  Name:     ${NAME}"
echo "  Region:   ${REGION}"
echo "  Account:  ${ACCOUNT_ID}"
echo "  ECR Host: ${ECR_HOST}"
echo "  Platform: ${PLATFORM}"
echo "  China:    ${IS_CHINA}"
echo "=============================================="
echo ""
echo "  Images to build:"
echo "    openclaw-saas-platform:${PLATFORM_VERSION}"
echo "    openclaw-saas-metrics-exporter:${METRICS_VERSION}"
echo "    openclaw-saas-billing-consumer:${BILLING_VERSION}"
echo ""

# ── ECR Login ─────────────────────────────────────────────────────
info "Logging in to ECR..."
aws ecr get-login-password $AWS_PROFILE_ARG --region "$REGION" \
  | docker login --username AWS --password-stdin "$ECR_HOST" 2>/dev/null \
  || error "ECR login failed"
success "ECR login"

# ── Create ECR repos (idempotent) ─────────────────────────────────
ECR_REPOS=(
  "openclaw-saas-platform"
  "openclaw-saas-metrics-exporter"
  "openclaw-saas-billing-consumer"
)

for repo in "${ECR_REPOS[@]}"; do
  info "Ensuring ECR repo: ${repo}"
  aws ecr create-repository $AWS_PROFILE_ARG \
    --repository-name "$repo" \
    --region "$REGION" 2>/dev/null || true
done
success "ECR repos ready"

# ── Build and push ────────────────────────────────────────────────
if $SKIP_BUILD; then
  warn "Skipping build (--skip-build)"
else
  # Image definitions: name, tag, dockerfile path, build context
  declare -A IMAGES
  IMAGES=(
    ["openclaw-saas-platform"]="${PLATFORM_VERSION}|${PLATFORM_DIR}/Dockerfile|${PLATFORM_DIR}"
    ["openclaw-saas-metrics-exporter"]="${METRICS_VERSION}|${PLATFORM_DIR}/metrics-exporter/Dockerfile|${PLATFORM_DIR}/metrics-exporter"
    ["openclaw-saas-billing-consumer"]="${BILLING_VERSION}|${PLATFORM_DIR}/billing/Dockerfile|${PLATFORM_DIR}/billing"
  )

  BUILD_FAIL=0
  BUILD_OK=0

  for img_name in "${!IMAGES[@]}"; do
    IFS='|' read -r img_tag dockerfile context <<< "${IMAGES[$img_name]}"
    full_image="${ECR_HOST}/${img_name}:${img_tag}"

    echo ""
    info "Building ${img_name}:${img_tag}..."
    info "  Dockerfile: ${dockerfile}"
    info "  Context:    ${context}"
    info "  Target:     ${full_image}"

    # Use docker build + push (more reliable with default docker driver)
    # docker buildx --push with the default driver can return non-zero even on success
    if docker build \
      -f "$dockerfile" \
      -t "$full_image" \
      "$context" && \
      docker push "$full_image"; then
      success "${img_name}:${img_tag} pushed to ECR"
      BUILD_OK=$((BUILD_OK + 1))
    else
      echo -e "${RED}[FAIL]${NC} ${img_name}:${img_tag} build/push failed"
      BUILD_FAIL=$((BUILD_FAIL + 1))
    fi
  done

  echo ""
  echo "=============================================="
  if [[ $BUILD_FAIL -eq 0 ]]; then
    echo -e "  ${GREEN}All ${BUILD_OK} images built and pushed successfully!${NC}"
  else
    echo -e "  ${YELLOW}${BUILD_OK} succeeded, ${BUILD_FAIL} FAILED${NC}"
  fi
  echo ""
  echo "  Images in ECR:"
  echo "    ${ECR_HOST}/openclaw-saas-platform:${PLATFORM_VERSION}"
  echo "    ${ECR_HOST}/openclaw-saas-metrics-exporter:${METRICS_VERSION}"
  echo "    ${ECR_HOST}/openclaw-saas-billing-consumer:${BILLING_VERSION}"
  echo ""
  echo "  Next: run validate-preparation.sh"
  echo "=============================================="

  [[ $BUILD_FAIL -gt 0 ]] && exit 1
fi
