#!/bin/bash
# =============================================================================
# install-helm.sh - 安装 Helm
# =============================================================================

set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/utils.sh"

HELM_VERSION="3.15.2"
ARCH=$(uname -m)

# 自动检测架构
case "$ARCH" in
    x86_64)  ARCH="amd64" ;;
    aarch64) ARCH="arm64" ;;
    armv7l)  ARCH="arm" ;;
    *)       log_error "不支持架构: $ARCH"; exit 1 ;;
esac

if command -v helm &> /dev/null; then
    log_warn "Helm 已存在: $(helm version --short)"
    exit 0
fi

log_info "安装 Helm ${HELM_VERSION} (${ARCH})..."

# 国内镜像
if [[ "${IS_CN:-false}" == "true" ]]; then
    HELM_URL="https://mirrors.huaweicloud.com/helm/v${HELM_VERSION}/helm-v${HELM_VERSION}-linux-${ARCH}.tar.gz"
else
    HELM_URL="https://get.helm.sh/helm-v${HELM_VERSION}-linux-${ARCH}.tar.gz"
fi

TMP_DIR=$(mktemp -d)
trap "rm -rf $TMP_DIR" EXIT

curl -sfL "$HELM_URL" | tar -xzf - -C "$TMP_DIR" linux-${ARCH}/helm
mv "$TMP_DIR/linux-${ARCH}/helm" /usr/local/bin/helm
chmod +x /usr/local/bin/helm

helm version --short
log_info "Helm 安装完成"

# 添加常用仓库
helm repo add stable https://charts.helm.sh/stable 2>/dev/null || true
helm repo add bitnami https://charts.bitnami.com/bitnami 2>/dev/null || true
helm repo update
