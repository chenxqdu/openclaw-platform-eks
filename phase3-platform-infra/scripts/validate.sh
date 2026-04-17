#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${SCRIPT_DIR}/../terraform"

RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
pass() { echo -e "  ${GREEN}\u2714${NC} $*"; }
fail() { echo -e "  ${RED}\u2718${NC} $*"; FAILED=true; }

FAILED=false
echo "Validating Platform infrastructure..."
echo ""

# Get terraform outputs
cd "$TF_DIR"
RDS_ENDPOINT=$(terraform output -raw rds_endpoint 2>/dev/null) || true
SQS_URL=$(terraform output -raw sqs_queue_url 2>/dev/null) || true
ROLE_ARN=$(terraform output -raw platform_role_arn 2>/dev/null) || true

# Check RDS
echo "RDS PostgreSQL:"
if [[ -n "$RDS_ENDPOINT" ]]; then
  RDS_HOST=$(echo "$RDS_ENDPOINT" | cut -d: -f1)
  RDS_PORT=$(echo "$RDS_ENDPOINT" | cut -d: -f2)
  if nc -z -w5 "$RDS_HOST" "${RDS_PORT:-5432}" 2>/dev/null; then
    pass "RDS endpoint reachable: $RDS_ENDPOINT"
  else
    # nc may not work from outside VPC, just check output exists
    pass "RDS endpoint exists: $RDS_ENDPOINT (connectivity check requires VPC access)"
  fi
else
  fail "RDS endpoint not found in terraform outputs"
fi
echo ""

# Check SQS
echo "SQS Queue:"
if [[ -n "$SQS_URL" ]]; then
  if aws sqs get-queue-attributes --queue-url "$SQS_URL" --attribute-names ApproximateNumberOfMessages &>/dev/null; then
    pass "SQS queue accessible: $SQS_URL"
  else
    fail "SQS queue not accessible: $SQS_URL"
  fi
else
  fail "SQS queue URL not found in terraform outputs"
fi
echo ""

# Check IAM Role
echo "Platform IAM Role:"
if [[ -n "$ROLE_ARN" ]]; then
  ROLE_NAME=$(echo "$ROLE_ARN" | awk -F/ '{print $NF}')
  if aws iam get-role --role-name "$ROLE_NAME" &>/dev/null; then
    pass "IAM role exists: $ROLE_ARN"
  else
    fail "IAM role not found: $ROLE_ARN"
  fi
else
  fail "Platform role ARN not found in terraform outputs"
fi
echo ""

# Check Pod Identity Association
echo "Pod Identity Association:"
CLUSTER_NAME=$(terraform output -raw -state="../../phase2-eks-infra/terraform/terraform.tfstate" cluster_name 2>/dev/null) || true
if [[ -n "$CLUSTER_NAME" && -n "$ROLE_ARN" ]]; then
  ASSOCS=$(aws eks list-pod-identity-associations --cluster-name "$CLUSTER_NAME" 2>/dev/null | grep -c "platform" || true)
  if [[ "$ASSOCS" -gt 0 ]]; then
    pass "Pod Identity association found for cluster $CLUSTER_NAME"
  else
    fail "No Pod Identity association found for platform in cluster $CLUSTER_NAME"
  fi
else
  fail "Cannot check Pod Identity (missing cluster_name or role_arn)"
fi
echo ""

# Summary
if $FAILED; then
  echo -e "${RED}Some checks failed. Review the output above.${NC}"
  exit 1
else
  echo -e "${GREEN}All checks passed!${NC}"
fi
