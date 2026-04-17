#!/usr/bin/env bash
# =============================================================================
# Two-Stage EKS Deployment
#
# Wraps phase2-eks-infra terraform with a two-stage apply to avoid the EKS
# access entry propagation delay issue.
#
# Problem: A single `terraform apply` creates the EKS cluster, access entries,
#          AND K8s resources (namespaces, StorageClasses, Helm releases) in one
#          pass. The kubernetes/helm providers try to authenticate before the
#          access entry has propagated to the API server, causing 403 errors.
#
# Solution: Stage 1 creates only VPC + EKS (pure AWS resources).
#           Then we wait for K8s API access to become available.
#           Stage 2 runs the full apply (K8s resources now succeed).
#
# Usage:
#   bash install-two-stage.sh                # uses existing terraform.tfvars
#   bash install-two-stage.sh --auto-approve # non-interactive
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${SCRIPT_DIR}/terraform"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
info()    { echo -e "${CYAN}[INFO]${NC}    $*"; }
success() { echo -e "${GREEN}[OK]${NC}      $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}    $*"; }
error()   { echo -e "${RED}[ERROR]${NC}   $*"; exit 1; }

AUTO_APPROVE=""
[[ "${1:-}" == "--auto-approve" ]] && AUTO_APPROVE="-auto-approve"

# --- Prerequisites -----------------------------------------------------------
for cmd in terraform aws kubectl; do
  command -v "$cmd" &>/dev/null || error "$cmd is required but not installed"
done

[[ -f "${TF_DIR}/terraform.tfvars" ]] || error "terraform.tfvars not found. Copy terraform.tfvars.example and edit it first."

# --- Init --------------------------------------------------------------------
info "Initializing Terraform..."
terraform -chdir="$TF_DIR" init -input=false

# --- Stage 1: VPC + EKS cluster (pure AWS resources) ------------------------
echo ""
echo "=============================================="
echo "  Stage 1/2: VPC + EKS Cluster"
echo "=============================================="
echo ""
info "Creating VPC and EKS cluster (no K8s resources yet)..."
terraform -chdir="$TF_DIR" apply \
  -target=module.vpc \
  -target=module.eks_cluster \
  $AUTO_APPROVE

# --- Configure kubectl -------------------------------------------------------
info "Configuring kubectl..."
eval "$(terraform -chdir="$TF_DIR" output -raw configure_kubectl)" 2>/dev/null
success "kubectl configured"

# --- Wait for K8s API access -------------------------------------------------
info "Waiting for K8s API access (access entry propagation)..."
MAX_ATTEMPTS=30
INTERVAL=10
for i in $(seq 1 $MAX_ATTEMPTS); do
  if kubectl get ns default &>/dev/null; then
    success "K8s API accessible (after $((i * INTERVAL - INTERVAL))s)"
    break
  fi
  if [[ $i -eq $MAX_ATTEMPTS ]]; then
    error "K8s API not accessible after $((MAX_ATTEMPTS * INTERVAL))s. Check access entries and IAM permissions."
  fi
  echo -e "  attempt $i/$MAX_ATTEMPTS — retrying in ${INTERVAL}s..."
  sleep $INTERVAL
done

# --- Stage 2: Full apply (K8s resources) -------------------------------------
echo ""
echo "=============================================="
echo "  Stage 2/2: Full Apply (K8s resources)"
echo "=============================================="
echo ""
info "Applying all remaining resources (namespaces, StorageClasses, Operator, etc.)..."
terraform -chdir="$TF_DIR" apply $AUTO_APPROVE

# --- Done --------------------------------------------------------------------
echo ""
success "=============================================="
success "  EKS deployment complete (two-stage)"
success "=============================================="
echo ""
info "kubectl:   $(terraform -chdir="$TF_DIR" output -raw configure_kubectl)"
info "cluster:   $(terraform -chdir="$TF_DIR" output -raw cluster_name)"
info "operator:  $(terraform -chdir="$TF_DIR" output -raw operator_namespace)"
info "namespace: $(terraform -chdir="$TF_DIR" output -raw openclaw_namespace)"
info "bedrock:   $(terraform -chdir="$TF_DIR" output -raw bedrock_role_arn)"
echo ""
