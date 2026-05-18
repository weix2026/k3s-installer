#!/bin/bash
# =============================================================================
# k3s-install.sh - K3s 安装与验证
# =============================================================================

install_k3s() {
    log_step "安装 K3s"
    
    if command -v k3s &> /dev/null; then
        log_warn "K3s 已存在 (v$(k3s --version | head -n1 | awk '{print $3}'))"
        log_warn "如需重装，请先运行 ./uninstall.sh"
        read -r -p "是否继续? [y/N] " confirm
        [[ "$confirm" =~ ^[Yy]$ ]] || exit 0
    fi
    
    local install_url
    if [[ "$IS_CN" == "true" ]]; then
        install_url="https://rancher-mirror.rancher.cn/k3s/k3s-install.sh"
        log_info "使用国内镜像安装..."
    else
        install_url="https://get.k3s.io"
        log_info "使用官方源安装..."
    fi
    
    # 根据节点等级调整安装参数
    local extra_args=""
    if [[ "$NODE_PROFILE" == "tiny" ]]; then
        extra_args="--disable traefik --disable servicelb --disable metrics-server --disable local-storage --disable-helm-controller --disable-cloud-controller"
        log_warn "tiny 模式: 禁用所有非核心组件"
    elif [[ "$NODE_PROFILE" == "minimal" ]]; then
        extra_args="--disable traefik --disable servicelb --disable metrics-server"
        log_warn "minimal 模式: 禁用 metrics-server 以节省资源"
    else
        extra_args="--disable traefik --disable servicelb"
    fi
    
    # 下载并执行安装
    if ! curl -sfL "$install_url" | INSTALL_K3S_MIRROR="${IS_CN}" INSTALL_K3S_EXEC="$extra_args" sh -s -; then
        log_error "K3s 安装失败"
        exit 1
    fi
    
    log_info "K3s 安装完成"
    
    # 等待节点 Ready
    log_info "等待节点就绪..."
    local attempts=0
    local max_attempts=60
    while [[ $attempts -lt $max_attempts ]]; do
        if kubectl get nodes 2>/dev/null | grep -q " Ready"; then
            log_info "节点已就绪"
            return 0
        fi
        attempts=$((attempts + 1))
        sleep 2
    done
    
    log_warn "节点就绪超时，请手动检查: kubectl get nodes"
}

verify_k3s() {
    log_step "验证 K3s 安装"
    
    if ! command -v k3s &> /dev/null; then
        log_error "k3s 命令未找到"
        return 1
    fi
    
    log_info "K3s 版本: $(k3s --version | head -n1)"
    log_info "节点状态:"
    kubectl get nodes -o wide 2>/dev/null || log_warn "无法获取节点状态"
    
    log_info "系统组件:"
    kubectl get pods -n kube-system -o wide 2>/dev/null || log_warn "无法获取系统 pod"
    
    log_info "kubeconfig: /etc/rancher/k3s/k3s.yaml"
    log_info "如需非 root 使用: export KUBECONFIG=/etc/rancher/k3s/k3s.yaml"
}
