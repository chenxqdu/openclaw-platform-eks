#!/usr/bin/env bash
# =============================================================================
# Setup development/build environment on Amazon Linux 2023 EC2
#
# Installs: system tools, AWS CLI v2, Docker + Buildx (QEMU), Node.js 22 (nvm),
#           Python 3.11+, Terraform >= 1.3.2, kubectl, Helm >= 3.x
#
# Handles both global and China (cn-northwest-1 / cn-north-1) regions.
#
# Usage:
#   bash setup-environment.sh
#
# Reference: openclaw-saas-gcr/EC2.md
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
info()    { echo -e "${CYAN}[info]${NC}  $*"; }
success() { echo -e "${GREEN}[ok]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[warn]${NC}  $*"; }
error()   { echo -e "${RED}[error]${NC} $*"; exit 1; }

# ── Detect architecture ──────────────────────────────────────────
ARCH=$(uname -m)
case "$ARCH" in
  x86_64)  ARCH_ALT="amd64" ;;
  aarch64) ARCH_ALT="arm64" ;;
  *)       error "Unsupported architecture: $ARCH" ;;
esac
info "Detected architecture: $ARCH ($ARCH_ALT)"

# ── Detect China region ──────────────────────────────────────────
IS_CHINA=false
CURRENT_REGION="${AWS_DEFAULT_REGION:-${AWS_REGION:-}}"
if [[ "$CURRENT_REGION" == cn-* ]]; then
  IS_CHINA=true
  info "China region detected: $CURRENT_REGION"
fi

# ── China mirror base URL (CloudFront-backed) ────────────────────
CHINA_MIRROR="https://dqz9mdd9dvd79.cloudfront.net/tools"

echo ""
echo "=============================================="
echo "  OpenClaw Platform - Environment Setup"
echo "  Architecture: $ARCH ($ARCH_ALT)"
echo "  China region: $IS_CHINA"
echo "=============================================="
echo ""

# ── 1. System tools ──────────────────────────────────────────────
info "Installing system tools..."
sudo yum install -y git tar gzip vim jq unzip make gcc gcc-c++ 2>&1 | tail -1
success "System tools installed"

# ── 2. AWS CLI v2 ────────────────────────────────────────────────
if command -v aws &>/dev/null; then
  info "AWS CLI already installed: $(aws --version 2>&1)"
else
  info "Installing AWS CLI v2..."
  if [[ "$ARCH" == "x86_64" ]]; then
    CLI_URL="https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip"
  else
    CLI_URL="https://awscli.amazonaws.com/awscli-exe-linux-aarch64.zip"
  fi
  curl -fsSL "$CLI_URL" -o /tmp/awscliv2.zip
  unzip -qo /tmp/awscliv2.zip -d /tmp
  sudo /tmp/aws/install --update
  rm -rf /tmp/aws /tmp/awscliv2.zip
  success "AWS CLI v2 installed"
fi

# ── 3. Docker ────────────────────────────────────────────────────
if command -v docker &>/dev/null && docker info &>/dev/null; then
  info "Docker already installed and running: $(docker --version)"
else
  info "Installing Docker..."
  sudo yum install -y docker
  sudo systemctl enable docker
  sudo systemctl start docker
  success "Docker installed and started"
fi

# Add current user to docker group (takes effect on next login)
if ! groups | grep -q '\bdocker\b'; then
  info "Adding $(whoami) to docker group..."
  sudo usermod -aG docker "$(whoami)"
  warn "Docker group added - you may need to log out and back in for it to take effect"
else
  info "User $(whoami) already in docker group"
fi

# ── 4. Docker Buildx ─────────────────────────────────────────────
BUILDX_VERSION="v0.21.2"
if docker buildx version &>/dev/null; then
  info "Docker Buildx already installed: $(docker buildx version 2>&1)"
else
  info "Installing Docker Buildx ${BUILDX_VERSION}..."
  mkdir -p ~/.docker/cli-plugins
  curl -fsSL "https://github.com/docker/buildx/releases/download/${BUILDX_VERSION}/buildx-${BUILDX_VERSION}.linux-${ARCH_ALT}" \
    -o ~/.docker/cli-plugins/docker-buildx
  chmod +x ~/.docker/cli-plugins/docker-buildx
  success "Docker Buildx installed: $(docker buildx version 2>&1)"
fi

# ── 5. QEMU + Buildx multi-arch builder ──────────────────────────
info "Registering QEMU for cross-architecture builds..."
# Use sudo for docker if user group change hasn't taken effect yet
DOCKER_CMD="docker"
if ! docker info &>/dev/null 2>&1; then
  DOCKER_CMD="sudo docker"
fi
$DOCKER_CMD run --privileged --rm tonistiigi/binfmt --install arm64 2>/dev/null || \
  $DOCKER_CMD run --privileged --rm tonistiigi/binfmt --install all 2>/dev/null || \
  warn "QEMU registration failed - cross-arch builds may not work until docker group takes effect"

# Create buildx builder for linux/arm64 if not present
if ! docker buildx inspect multiarch &>/dev/null 2>&1; then
  info "Creating buildx builder 'multiarch'..."
  $DOCKER_CMD buildx create --name multiarch --use 2>/dev/null || true
  $DOCKER_CMD buildx inspect multiarch --bootstrap 2>/dev/null || true
  success "Buildx builder 'multiarch' created"
else
  info "Buildx builder 'multiarch' already exists"
  $DOCKER_CMD buildx use multiarch 2>/dev/null || true
fi

# ── 6. Node.js 22.x via nvm ──────────────────────────────────────
export NVM_DIR="${HOME}/.nvm"
if [[ ! -d "$NVM_DIR" ]]; then
  info "Installing nvm..."
  curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
fi
# shellcheck source=/dev/null
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"

if command -v node &>/dev/null && [[ "$(node --version)" == v22.* ]]; then
  info "Node.js 22.x already installed: $(node --version)"
else
  info "Installing Node.js 22.x..."
  nvm install 22
  nvm use 22
  nvm alias default 22
  success "Node.js installed: $(node --version)"
fi

# ── 7. Python 3.11+ ──────────────────────────────────────────────
PYTHON_OK=false
if command -v python3 &>/dev/null; then
  PY_VER=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')
  PY_MAJOR=$(echo "$PY_VER" | cut -d. -f1)
  PY_MINOR=$(echo "$PY_VER" | cut -d. -f2)
  if [[ "$PY_MAJOR" -ge 3 && "$PY_MINOR" -ge 11 ]]; then
    PYTHON_OK=true
    info "Python $PY_VER already meets requirement (>= 3.11)"
  fi
fi

if ! $PYTHON_OK; then
  info "Installing Python 3.11..."
  # Amazon Linux 2023 may have python3.11 available via dnf
  if sudo yum install -y python3.11 python3.11-pip 2>/dev/null; then
    # Create alternatives or symlink if needed
    if ! python3.11 --version &>/dev/null; then
      warn "python3.11 installed but not in PATH"
    else
      success "Python 3.11 installed: $(python3.11 --version)"
    fi
  else
    warn "Could not install python3.11 via yum - system python3 is $(python3 --version 2>&1)"
    warn "Consider using pyenv if Python 3.11+ is strictly required"
  fi
fi

# ── 8. Terraform ──────────────────────────────────────────────────
TERRAFORM_VERSION="1.11.4"
if command -v terraform &>/dev/null; then
  INSTALLED_TF=$(terraform version -json 2>/dev/null | jq -r '.terraform_version' 2>/dev/null || terraform version | head -1 | grep -oP '[\d.]+')
  info "Terraform already installed: v${INSTALLED_TF}"
else
  info "Installing Terraform ${TERRAFORM_VERSION}..."
  curl -fsSL "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${ARCH_ALT}.zip" \
    -o /tmp/terraform.zip
  unzip -qo /tmp/terraform.zip -d /tmp
  sudo install -o root -g root -m 0755 /tmp/terraform /usr/local/bin/terraform
  rm -f /tmp/terraform.zip /tmp/terraform
  success "Terraform installed: $(terraform version | head -1)"
fi

# ── 9. kubectl ────────────────────────────────────────────────────
if command -v kubectl &>/dev/null; then
  info "kubectl already installed: $(kubectl version --client --short 2>/dev/null || kubectl version --client 2>&1 | head -1)"
else
  info "Installing kubectl..."
  if $IS_CHINA; then
    info "Using China mirror for kubectl..."
    curl -fsSL "${CHINA_MIRROR}/kubectl" -o /tmp/kubectl || \
      curl -fsSL "https://dl.k8s.io/release/$(curl -sL https://dl.k8s.io/release/stable.txt)/bin/linux/${ARCH_ALT}/kubectl" -o /tmp/kubectl
  else
    KUBECTL_VER=$(curl -sL https://dl.k8s.io/release/stable.txt)
    curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VER}/bin/linux/${ARCH_ALT}/kubectl" -o /tmp/kubectl
  fi
  sudo install -o root -g root -m 0755 /tmp/kubectl /usr/local/bin/kubectl
  rm -f /tmp/kubectl
  success "kubectl installed: $(kubectl version --client --short 2>/dev/null || kubectl version --client 2>&1 | head -1)"
fi

# ── 10. Helm ──────────────────────────────────────────────────────
if command -v helm &>/dev/null; then
  info "Helm already installed: $(helm version --short 2>&1)"
else
  info "Installing Helm..."
  if $IS_CHINA; then
    info "Using China mirror for Helm..."
    if curl -fsSL "${CHINA_MIRROR}/helm.tar.gz" -o /tmp/helm.tar.gz 2>/dev/null; then
      tar xzf /tmp/helm.tar.gz -C /tmp
      sudo mv "/tmp/linux-${ARCH_ALT}/helm" /usr/local/bin/helm
      rm -rf /tmp/helm.tar.gz "/tmp/linux-${ARCH_ALT}"
    else
      warn "China mirror failed, falling back to official installer..."
      curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
    fi
  else
    curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
  fi
  success "Helm installed: $(helm version --short 2>&1)"
fi

# ── Version Summary ──────────────────────────────────────────────
echo ""
echo "=============================================="
echo "  Environment Setup Complete"
echo "=============================================="
echo ""
echo "  Tool Versions:"
echo "  ─────────────────────────────────────────"
printf "  %-20s %s\n" "AWS CLI:" "$(aws --version 2>&1 | awk '{print $1}')"
printf "  %-20s %s\n" "Docker:" "$(docker --version 2>&1 | grep -oP '[\d.]+'  | head -1)"
printf "  %-20s %s\n" "Docker Buildx:" "$(docker buildx version 2>&1 | grep -oP 'v[\d.]+' | head -1)"
printf "  %-20s %s\n" "Node.js:" "$(node --version 2>&1)"
printf "  %-20s %s\n" "Python:" "$(python3 --version 2>&1 | awk '{print $2}')"
printf "  %-20s %s\n" "Terraform:" "$(terraform version 2>&1 | head -1 | grep -oP 'v[\d.]+')"
printf "  %-20s %s\n" "kubectl:" "$(kubectl version --client --short 2>/dev/null || kubectl version --client 2>&1 | grep -oP 'v[\d.]+' | head -1)"
printf "  %-20s %s\n" "Helm:" "$(helm version --short 2>&1)"
printf "  %-20s %s\n" "jq:" "$(jq --version 2>&1)"
printf "  %-20s %s\n" "make:" "$(make --version 2>&1 | head -1)"
echo "  ─────────────────────────────────────────"
echo ""

if ! groups | grep -q '\bdocker\b'; then
  warn "ACTION REQUIRED: Log out and back in for docker group to take effect."
  warn "Then run: docker info"
fi

success "All tools installed. Ready for build-and-push.sh"
