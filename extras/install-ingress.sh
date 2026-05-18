#!/bin/bash
# =============================================================================
# install-ingress.sh - 安装 Ingress-NGINX (替代 Traefik)
# =============================================================================

set -euo pipefail

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/utils.sh"

log_step "安装 Ingress-NGINX"

if ! command -v kubectl &> /dev/null; then
    log_error "kubectl 未找到"
    exit 1
fi

if ! command -v helm &> /dev/null; then
    log_warn "Helm 未安装，跳过 Ingress-NGINX"
    exit 0
fi

helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx 2>/dev/null || true
helm repo update

# 国内镜像替换
if [[ "${IS_CN:-false}" == "true" ]]; then
    helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
        --namespace ingress-nginx \
        --create-namespace \
        --set controller.image.registry=registry.cn-hangzhou.aliyuncs.com \
        --set controller.image.image=google_containers/nginx-ingress-controller \
        --set controller.admissionWebhooks.patch.image.registry=registry.cn-hangzhou.aliyuncs.com \
        --set controller.admissionWebhooks.patch.image.image=google_containers/kube-webhook-certgen \
        --wait \
        --timeout 5m 2>/dev/null || {
        log_warn "Helm 安装失败，尝试 manifest 方式..."
        kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.10.1/deploy/static/provider/cloud/deploy.yaml 2>/dev/null || true
    }
else
    helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
        --namespace ingress-nginx \
        --create-namespace \
        --wait \
        --timeout 5m 2>/dev/null || {
        log_warn "Helm 安装失败，尝试 manifest 方式..."
        kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.10.1/deploy/static/provider/cloud/deploy.yaml 2>/dev/null || true
    }
fi

log_info "Ingress-NGINX 安装完成"
log_info "默认 ingress class: nginx"
