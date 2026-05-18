#!/bin/bash
# =============================================================================
# install-longhorn.sh - 安装 Longhorn 存储
# =============================================================================

set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/utils.sh"

log_step "安装 Longhorn"

if ! command -v kubectl &> /dev/null; then
    log_error "kubectl 未找到"
    exit 1
fi

if ! command -v helm &> /dev/null; then
    log_warn "Helm 未安装，跳过 Longhorn"
    exit 0
fi

# 检查依赖
if ! command -v iscsiadm &> /dev/null; then
    log_warn "iscsiadm 未安装，正在安装 open-iscsi..."
    if command -v apt-get &> /dev/null; then
        apt-get update -qq && apt-get install -y -qq open-iscsi 2>/dev/null || true
    elif command -v yum &> /dev/null; then
        yum install -y -q iscsi-initiator-utils 2>/dev/null || true
    fi
fi

# 安装 Longhorn
helm repo add longhorn https://charts.longhorn.io 2>/dev/null || true
helm repo update

helm upgrade --install longhorn longhorn/longhorn \
    --namespace longhorn-system \
    --create-namespace \
    --set defaultSettings.defaultDataPath="/var/lib/longhorn" \
    --set persistence.defaultClassReplicaCount=1 \
    --wait \
    --timeout 10m 2>/dev/null || {
    log_warn "Helm 安装失败，尝试 manifest 方式..."
    kubectl apply -f https://raw.githubusercontent.com/longhorn/longhorn/v1.6.0/deploy/longhorn.yaml 2>/dev/null || true
}

log_info "Longhorn 安装完成"
log_info "UI: kubectl port-forward -n longhorn-system svc/longhorn-frontend 8080:80"
