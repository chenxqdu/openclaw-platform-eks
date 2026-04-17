#!/usr/bin/env bash
# =============================================================================
# Validate Phase 1 preparation
#
# Checks:
#   1. All required tools are installed
#   2. AWS credentials work
#   3. Docker buildx is available
#   4. ECR images exist for the 3 platform repos
#
# Usage:
#   bash validate-preparation.sh
#   bash validate-preparation.sh --region cn-northwest-1 --profile zhy
#
# Flags:
#   --region      AWS region (default: us-west-2)
#   --name        Resource name prefix (default: openclaw-eks)
#   --profile     AWS CLI profile
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
PASS="${GREEN}[PASS]${NC}"
FAIL="${RED}[FAIL]${NC}"
WARN="${YELLOW}[WARN]${NC}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PHASE1_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PLATFORM_DIR="${PHASE1_DIR}/platform"

# ── Defaults ──────────────────────────────────────────────────────
REGION="us-west-2"
NAME="openclaw-eks"
AWS_PROFILE_ARG=""

# ── Parse args ────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case $1 in
    --region)   REGION="$2"; shift 2 ;;
    --name)     NAME="$2"; shift 2 ;;
    --profile)  AWS_PROFILE_ARG="--profile $2"; export AWS_PROFILE="$2"; shift 2 ;;
    *)          echo "Unknown flag: $1"; exit 1 ;;
  esac
done

IS_CHINA=false
[[ "$REGION" == cn-* ]] && IS_CHINA=true

echo ""
echo "=============================================="
echo "  Phase 1 - Preparation Validation"
echo "  Region: ${REGION}"
echo "=============================================="
echo ""

TOTAL=0
PASSED=0
FAILED=0

check() {
  local label="$1"
  local result="$2"  # 0 = pass, nonzero = fail
  local detail="${3:-}"
  TOTAL=$((TOTAL + 1))
  if [[ "$result" -eq 0 ]]; then
    PASSED=$((PASSED + 1))
    if [[ -n "$detail" ]]; then
      echo -e "  ${PASS} ${label} (${detail})"
    else
      echo -e "  ${PASS} ${label}"
    fi
  else
    FAILED=$((FAILED + 1))
    if [[ -n "$detail" ]]; then
      echo -e "  ${FAIL} ${label} (${detail})"
    else
      echo -e "  ${FAIL} ${label}"
    fi
  fi
}

check_warn() {
  local label="$1"
  local detail="${2:-}"
  TOTAL=$((TOTAL + 1))
  PASSED=$((PASSED + 1))
  if [[ -n "$detail" ]]; then
    echo -e "  ${WARN} ${label} (${detail})"
  else
    echo -e "  ${WARN} ${label}"
  fi
}

# ── 1. Required tools ────────────────────────────────────────────
echo "  --- Required Tools ---"

TOOLS=("terraform" "aws" "kubectl" "helm" "docker" "node" "python3" "jq")
for tool in "${TOOLS[@]}"; do
  if command -v "$tool" &>/dev/null; then
    case "$tool" in
      terraform) ver=$(terraform version 2>&1 | head -1 | grep -oP 'v[\d.]+' || echo "unknown") ;;
      aws)       ver=$(aws --version 2>&1 | awk '{print $1}' || echo "unknown") ;;
      kubectl)   ver=$(kubectl version --client --short 2>/dev/null || kubectl version --client 2>&1 | grep -oP 'v[\d.]+' | head -1 || echo "unknown") ;;
      helm)      ver=$(helm version --short 2>&1 || echo "unknown") ;;
      docker)    ver=$(docker --version 2>&1 | grep -oP '[\d.]+' | head -1 || echo "unknown") ;;
      node)      ver=$(node --version 2>&1 || echo "unknown") ;;
      python3)   ver=$(python3 --version 2>&1 | awk '{print $2}' || echo "unknown") ;;
      jq)        ver=$(jq --version 2>&1 || echo "unknown") ;;
      *)         ver="installed" ;;
    esac
    check "$tool" 0 "$ver"
  else
    check "$tool" 1 "not found"
  fi
done

# ── 2. AWS credentials ───────────────────────────────────────────
echo ""
echo "  --- AWS Credentials ---"

AWS_IDENTITY=""
if AWS_IDENTITY=$(aws sts get-caller-identity $AWS_PROFILE_ARG --region "$REGION" --output json 2>&1); then
  ACCOUNT_ID=$(echo "$AWS_IDENTITY" | jq -r '.Account')
  ARN=$(echo "$AWS_IDENTITY" | jq -r '.Arn')
  check "AWS credentials" 0 "Account: ${ACCOUNT_ID}"
  echo -e "         ARN: ${ARN}"
else
  check "AWS credentials" 1 "sts get-caller-identity failed"
  ACCOUNT_ID=""
fi

# ── 3. Docker buildx ─────────────────────────────────────────────
echo ""
echo "  --- Docker Buildx ---"

if docker buildx version &>/dev/null; then
  BUILDX_VER=$(docker buildx version 2>&1 | grep -oP 'v[\d.]+' | head -1 || echo "unknown")
  check "docker buildx" 0 "$BUILDX_VER"
else
  check "docker buildx" 1 "not available"
fi

# Check for multiarch builder
if docker buildx ls 2>/dev/null | grep -q "multiarch"; then
  BUILDER_PLATFORMS=$(docker buildx inspect multiarch 2>/dev/null | grep -oP 'Platforms:.*' | head -1 || echo "")
  check "buildx multiarch builder" 0 "${BUILDER_PLATFORMS:-present}"
else
  check_warn "buildx multiarch builder" "not found - run setup-environment.sh"
fi

# ── 4. ECR images ─────────────────────────────────────────────────
echo ""
echo "  --- ECR Images ---"

if [[ -n "$ACCOUNT_ID" ]]; then
  if $IS_CHINA; then
    ECR_HOST="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com.cn"
  else
    ECR_HOST="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
  fi

  # Read expected versions
  PLATFORM_VERSION=""
  METRICS_VERSION=""
  BILLING_VERSION=""
  [[ -f "$PLATFORM_DIR/VERSION" ]] && PLATFORM_VERSION="v$(cat "$PLATFORM_DIR/VERSION")"
  [[ -f "$PLATFORM_DIR/metrics-exporter/VERSION" ]] && METRICS_VERSION="v$(cat "$PLATFORM_DIR/metrics-exporter/VERSION")"
  [[ -f "$PLATFORM_DIR/billing/VERSION" ]] && BILLING_VERSION="v$(cat "$PLATFORM_DIR/billing/VERSION")"

  ECR_IMAGES=(
    "openclaw-saas-platform|${PLATFORM_VERSION}"
    "openclaw-saas-metrics-exporter|${METRICS_VERSION}"
    "openclaw-saas-billing-consumer|${BILLING_VERSION}"
  )

  for entry in "${ECR_IMAGES[@]}"; do
    REPO="${entry%%|*}"
    TAG="${entry##*|}"

    if [[ -z "$TAG" ]]; then
      check "$REPO" 1 "VERSION file not found"
      continue
    fi

    # Check if repo exists and image tag is present
    IMG_INFO=$(aws ecr describe-images $AWS_PROFILE_ARG \
      --repository-name "$REPO" \
      --image-ids imageTag="$TAG" \
      --region "$REGION" \
      --query 'imageDetails[0].imagePushedAt' \
      --output text 2>/dev/null || echo "")

    if [[ -n "$IMG_INFO" && "$IMG_INFO" != "None" ]]; then
      check "${REPO}:${TAG}" 0 "pushed ${IMG_INFO}"
    else
      check "${REPO}:${TAG}" 1 "not found in ECR"
    fi
  done
else
  check "ECR images" 1 "skipped - no AWS credentials"
fi

# ── Summary ───────────────────────────────────────────────────────
echo ""
echo "=============================================="
if [[ $FAILED -eq 0 ]]; then
  echo -e "  ${GREEN}All ${PASSED}/${TOTAL} checks passed!${NC}"
  echo ""
  echo "  Phase 1 preparation is complete."
  echo "  Next: proceed to Phase 2 (EKS infrastructure)"
else
  echo -e "  ${YELLOW}${PASSED}/${TOTAL} passed, ${FAILED} failed${NC}"
  echo ""
  echo "  Fix the failed checks before proceeding."
  echo "  Run setup-environment.sh to install missing tools."
  echo "  Run build-and-push.sh to build and push images."
fi
echo "=============================================="
echo ""

exit $FAILED
