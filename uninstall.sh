#!/bin/bash
# =============================================================================
# uninstall.sh - 完整卸载 K3s 及所有可选组件
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/utils.sh"

# 颜色定义
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
NC='\033[0m'

log_warn() { echo -e "${YELLOW}[!]${NC} $*"; }
log_info() { echo -e "${GREEN}[✓]${NC} $*"; }
log_error() { echo -e "${RED}[✗]${NC} $*"; }

FORCE=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --force|-f)
            FORCE=true
            shift
            ;;
        --help|-h)
            echo "用法: ./uninstall.sh [--force]"
            echo "  --force  跳过确认，直接卸载"
            exit 0
            ;;
        *)
            shift
            ;;
    esac
done

if [[ "$FORCE" != true ]]; then
    echo "⚠️  这将完全卸载 K3s 及其所有组件、配置和数据！"
    read -r -p "确认卸载? [y/N] " confirm
    [[ "$confirm" =~ ^[Yy]$ ]] || exit 0
fi

log_step() { echo -e "\n\033[0;34m=== $* ===\033[0m"; }

# 1. 卸载可选组件
log_step "卸载可选组件"

# Helm
if command -v helm &> /dev/null; then
    log_warn "卸载 Helm..."
    rm -f /usr/local/bin/helm || true
    rm -rf "$HOME/.cache/helm" "$HOME/.config/helm" || true
fi

# MetalLB
if kubectl get namespace metallb-system &> /dev/null; then
    log_warn "卸载 MetalLB..."
    helm uninstall metallb -n metallb-system 2>/dev/null || true
    kubectl delete namespace metallb-system --wait=false 2>/dev/null || true
fi

# Ingress-NGINX
if kubectl get namespace ingress-nginx &> /dev/null; then
    log_warn "卸载 Ingress-NGINX..."
    helm uninstall ingress-nginx -n ingress-nginx 2>/dev/null || true
    kubectl delete namespace ingress-nginx --wait=false 2>/dev/null || true
fi

# Longhorn
if kubectl get namespace longhorn-system &> /dev/null; then
    log_warn "卸载 Longhorn..."
    kubectl delete -f https://raw.githubusercontent.com/longhorn/longhorn/v1.6.0/deploy/longhorn.yaml 2>/dev/null || true
    helm uninstall longhorn -n longhorn-system 2>/dev/null || true
    kubectl delete namespace longhorn-system --wait=false 2>/dev/null || true
fi

# 2. 卸载 K3s
log_step "卸载 K3s"

if [[ -f /usr/local/bin/k3s-uninstall.sh ]]; then
    log_info "执行官方卸载脚本..."
    /usr/local/bin/k3s-uninstall.sh || true
elif command -v k3s &> /dev/null; then
    log_warn "使用 k3s-killall.sh..."
    /usr/local/bin/k3s-killall.sh 2>/dev/null || true
fi

# 3. 清理残留
log_step "清理残留"

# 删除 K3s 目录和配置
rm -rf /etc/rancher/k3s || true
rm -rf /var/lib/rancher/k3s || true
rm -rf /var/lib/kubelet || true
rm -rf /run/k3s || true
rm -rf /run/flannel || true
rm -f /usr/local/bin/k3s || true
rm -f /usr/local/bin/kubectl || true
rm -f /usr/local/bin/crictl || true
rm -f /usr/local/bin/ctr || true

# 清理 systemd/OpenRC 服务
if [[ -d /run/systemd/system ]]; then
    systemctl disable k3s 2>/dev/null || true
    rm -f /etc/systemd/system/k3s.service || true
    rm -f /etc/systemd/system/k3s-agent.service || true
    systemctl daemon-reload 2>/dev/null || true
elif [[ -f /sbin/openrc-run ]] || [[ -d /etc/init.d ]]; then
    rc-update del k3s default 2>/dev/null || true
    rm -f /etc/init.d/k3s || true
fi

# 清理网络残留
ip link delete cni0 2>/dev/null || true
ip link delete flannel.1 2>/dev/null || true
ip link delete vxlan.calico 2>/dev/null || true

# 清理 iptables 规则 (iptables -F 在 container 环境里可能报错)
iptables -F 2>/dev/null || true
iptables -t nat -F 2>/dev/null || true
iptables -t mangle -F 2>/dev/null || true
ip6tables -F 2>/dev/null || true
ip6tables -t nat -F 2>/dev/null || true

# 4. 清理镜像缓存 (可选)
log_step "清理镜像缓存"
rm -rf /var/lib/rancher/k3s/agent/containerd/io.containerd.content.v1.content 2>/dev/null || true

log_info "✅ 卸载完成"
log_warn "如需完全清理，建议重启服务器"
