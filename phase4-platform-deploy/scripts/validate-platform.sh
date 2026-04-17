#!/usr/bin/env bash
set -euo pipefail

###############################################################################
# validate-platform.sh - Validate the OpenClaw Platform deployment
###############################################################################

# --- Color output helpers ---------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

PASS="${GREEN}[PASS]${NC}"
FAIL="${RED}[FAIL]${NC}"
SKIP="${YELLOW}[SKIP]${NC}"

ERRORS=0

check_pass() { echo -e "  ${PASS} $*"; }
check_fail() { echo -e "  ${FAIL} $*"; ERRORS=$((ERRORS + 1)); }
check_skip() { echo -e "  ${SKIP} $*"; }
info()       { echo -e "${BLUE}[INFO]${NC}    $*"; }

NAMESPACE="openclaw-platform"

echo ""
echo "========================================="
echo "  OpenClaw Platform Validation"
echo "========================================="
echo ""

# --- 1. Check namespace exists ----------------------------------------------
info "Checking namespace..."
if kubectl get namespace "${NAMESPACE}" &>/dev/null; then
  check_pass "Namespace '${NAMESPACE}' exists"
else
  check_fail "Namespace '${NAMESPACE}' not found"
fi

# --- 2. Check platform-api deployment is Available --------------------------
info "Checking platform-api deployment..."
if kubectl get deployment platform-api -n "${NAMESPACE}" &>/dev/null; then
  AVAILABLE=$(kubectl get deployment platform-api -n "${NAMESPACE}" \
    -o jsonpath='{.status.conditions[?(@.type=="Available")].status}')
  if [[ "${AVAILABLE}" == "True" ]]; then
    check_pass "Deployment 'platform-api' is Available"
  else
    check_fail "Deployment 'platform-api' is NOT Available (status: ${AVAILABLE:-unknown})"
  fi
else
  check_fail "Deployment 'platform-api' not found"
fi

# --- 3. Check billing-consumer deployment is Available ----------------------
info "Checking billing-consumer deployment..."
if kubectl get deployment billing-consumer -n "${NAMESPACE}" &>/dev/null; then
  AVAILABLE=$(kubectl get deployment billing-consumer -n "${NAMESPACE}" \
    -o jsonpath='{.status.conditions[?(@.type=="Available")].status}')
  if [[ "${AVAILABLE}" == "True" ]]; then
    check_pass "Deployment 'billing-consumer' is Available"
  else
    check_fail "Deployment 'billing-consumer' is NOT Available (status: ${AVAILABLE:-unknown})"
  fi
else
  check_fail "Deployment 'billing-consumer' not found"
fi

# --- 4. Check platform-secret exists ----------------------------------------
info "Checking platform-secret..."
if kubectl get secret platform-secret -n "${NAMESPACE}" &>/dev/null; then
  check_pass "Secret 'platform-secret' exists"
else
  check_fail "Secret 'platform-secret' not found"
fi

# --- 5. Check platform-api ServiceAccount exists ----------------------------
info "Checking platform-api ServiceAccount..."
if kubectl get serviceaccount platform-api -n "${NAMESPACE}" &>/dev/null; then
  check_pass "ServiceAccount 'platform-api' exists"
else
  check_fail "ServiceAccount 'platform-api' not found"
fi

# --- 6. Port-forward and check /health -------------------------------------
info "Checking /health endpoint via port-forward..."
LOCAL_PORT=18000

# Start port-forward in the background
kubectl port-forward svc/platform-api -n "${NAMESPACE}" "${LOCAL_PORT}:80" &>/dev/null &
PF_PID=$!

# Give it a moment to establish
sleep 3

HEALTH_OK=false
if kill -0 "${PF_PID}" 2>/dev/null; then
  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "http://localhost:${LOCAL_PORT}/health" 2>/dev/null || echo "000")
  if [[ "${HTTP_CODE}" == "200" ]]; then
    check_pass "/health returned HTTP 200"
    HEALTH_OK=true
  else
    check_fail "/health returned HTTP ${HTTP_CODE} (expected 200)"
  fi
else
  check_fail "Port-forward failed to start"
fi

# --- 7. Check /console/ endpoint -------------------------------------------
if [[ "${HEALTH_OK}" == "true" ]] && kill -0 "${PF_PID}" 2>/dev/null; then
  info "Checking /console/ endpoint..."
  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 10 "http://localhost:${LOCAL_PORT}/console/" 2>/dev/null || echo "000")
  if [[ "${HTTP_CODE}" == "200" ]]; then
    check_pass "/console/ returned HTTP 200"
  else
    check_fail "/console/ returned HTTP ${HTTP_CODE} (expected 200)"
  fi
else
  if [[ "${HEALTH_OK}" == "false" ]]; then
    check_skip "/console/ check skipped (port-forward not available)"
  fi
fi

# Clean up port-forward
kill "${PF_PID}" 2>/dev/null || true
wait "${PF_PID}" 2>/dev/null || true

# --- Summary ----------------------------------------------------------------
echo ""
echo "========================================="
if [[ ${ERRORS} -eq 0 ]]; then
  echo -e "  ${GREEN}All checks passed!${NC}"
else
  echo -e "  ${RED}${ERRORS} check(s) failed.${NC}"
fi
echo "========================================="
echo ""

exit ${ERRORS}
