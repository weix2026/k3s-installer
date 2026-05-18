#!/bin/bash
# =============================================================================
# install-metallb.sh - 安装 MetalLB (替代 K3s 内置 ServiceLB)
# =============================================================================

set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/utils.sh"

log_step "安装 MetalLB"

# 检查 K3s
if ! command -v kubectl &> /dev/null; then
    log_error "kubectl 未找到，请先安装 K3s"
    exit 1
fi

# 安装 Helm 图表
if ! command -v helm &> /dev/null; then
    log_warn "Helm 未安装，跳过 MetalLB"
    exit 0
fi

# 获取节点 IP 范围
NODE_IP=$(hostname -I | awk '{print $1}')
IP_PREFIX=$(echo "$NODE_IP" | cut -d. -f1-3)

cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: metallb-system
  labels:
    pod-security.kubernetes.io/enforce: privileged
    pod-security.kubernetes.io/audit: privileged
    pod-security.kubernetes.io/warn: privileged
EOF

# 使用 Helm 安装
helm repo add metallb https://metallb.github.io/metallb 2>/dev/null || true
helm repo update

helm upgrade --install metallb metallb/metallb \
    --namespace metallb-system \
    --wait \
    --timeout 5m \
    2>/dev/null || {
    log_warn "Helm 安装失败，尝试 manifest 方式..."
    kubectl apply -f https://raw.githubusercontent.com/metallb/metallb/v0.14.5/config/manifests/metallb-native.yaml 2>/dev/null || true
}

# 配置 IP 池
log_info "配置 IP 池 ${IP_PREFIX}.240-${IP_PREFIX}.250..."
cat <<EOF | kubectl apply -f -
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: default-pool
  namespace: metallb-system
spec:
  addresses:
    - ${IP_PREFIX}.240-${IP_PREFIX}.250
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: default
  namespace: metallb-system
EOF

log_info "MetalLB 安装完成"
log_info "LoadBalancer IP 范围: ${IP_PREFIX}.240-${IP_PREFIX}.250"
