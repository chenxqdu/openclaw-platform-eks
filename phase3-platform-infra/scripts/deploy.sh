#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${SCRIPT_DIR}/../terraform"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
info()    { echo -e "${CYAN}[info]${NC}  $*"; }
success() { echo -e "${GREEN}[ok]${NC}    $*"; }
error()   { echo -e "${RED}[error]${NC} $*"; exit 1; }

info "Deploying Platform infrastructure (RDS, SQS, S3, IAM)..."

# Check prerequisites
for cmd in terraform aws; do
  command -v "$cmd" &>/dev/null || error "$cmd is required but not installed"
done

# Check phase2 state exists
PHASE2_STATE="${TF_DIR}/../../phase2-eks-infra/terraform/terraform.tfstate"
if [[ ! -f "$PHASE2_STATE" ]]; then
  error "Phase 2 terraform state not found at: $PHASE2_STATE"
  echo "  Run phase2 deployment first: cd phase2-eks-infra && ./scripts/install.sh"
fi

cd "$TF_DIR"
info "Running terraform init..."
terraform init -input=false

info "Running terraform apply..."
terraform apply

success "Platform infrastructure deployed successfully!"
echo ""
info "Outputs:"
terraform output
