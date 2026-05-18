#!/bin/bash
# =============================================================================
# env-check.sh - 环境探测（网络、OS、资源）
# =============================================================================

OS_TYPE=""
OS_VERSION=""
IS_CN="false"
GH_PROXY=""
CPU_CORES=0
TOTAL_MEM_MB=0
CPU_RESERVED=""
MEM_RESERVED=""
KUBE_RESERVED_CPU=""
KUBE_RESERVED_MEM=""

# 检测操作系统
detect_os() {
    log_step "环境检测"
    
    if [[ -f /etc/os-release ]]; then
        . /etc/os-release
        OS_TYPE="$ID"
        OS_VERSION="$VERSION_ID"
        log_info "OS: $NAME $VERSION_ID"
    elif command -v lsb_release &>/dev/null; then
        OS_TYPE=$(lsb_release -si | tr '[:upper:]' '[:lower:]')
        OS_VERSION=$(lsb_release -sr)
        log_info "OS: $OS_TYPE $OS_VERSION (via lsb)"
    else
        log_warn "无法识别 OS，假设为通用 Linux"
        OS_TYPE="unknown"
    fi
    
    # 检测 init 系统
    if [[ -d /run/systemd/system ]]; then
        log_info "Init: systemd"
    elif [[ -f /sbin/openrc-run ]] || [[ -f /etc/init.d ]]; then
        log_info "Init: OpenRC"
        log_warn "OpenRC 环境下 K3s 服务管理需手动调整"
    else
        log_warn "未知 init 系统"
    fi
}

# 检测系统资源 - 自适应预留
detect_resources() {
    CPU_CORES=$(nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo)
    TOTAL_MEM_MB=$(free -m | awk '/^Mem:/ {print $2}')
    
    log_info "CPU: ${CPU_CORES} 核, 内存: ${TOTAL_MEM_MB}MB"
    
    # 自适应资源预留
    # 小节点 (<= 2C4G): 最小预留，否则 k3s 自己都跑不动
    # 中节点 (4C8G): 标准预留
    # 大节点 (>= 8C16G): 标准预留
    if [[ $CPU_CORES -le 2 ]] && [[ $TOTAL_MEM_MB -le 4096 ]]; then
        log_warn "小节点 detected - 使用最小资源预留"
        CPU_RESERVED="200m"
        MEM_RESERVED="512Mi"
        KUBE_RESERVED_CPU="100m"
        KUBE_RESERVED_MEM="128Mi"
    elif [[ $CPU_CORES -le 4 ]] && [[ $TOTAL_MEM_MB -le 8192 ]]; then
        log_info "中节点 detected - 使用标准资源预留"
        CPU_RESERVED="500m"
        MEM_RESERVED="1Gi"
        KUBE_RESERVED_CPU="200m"
        KUBE_RESERVED_MEM="256Mi"
    else
        log_info "大节点 detected - 使用生产级资源预留"
        CPU_RESERVED="1000m"
        MEM_RESERVED="2Gi"
        KUBE_RESERVED_CPU="500m"
        KUBE_RESERVED_MEM="512Mi"
    fi
    
    log_info "预留: system=${CPU_RESERVED}/${MEM_RESERVED}, kube=${KUBE_RESERVED_CPU}/${KUBE_RESERVED_MEM}"
}

# 检测网络环境 - 地理位置与代理
detect_network() {
    log_step "网络环境检测"
    
    local country
    country=$(curl -s --connect-timeout 3 https://ipapi.co/country/ 2>/dev/null || echo "Unknown")
    country=$(echo "$country" | tr '[:lower:]' '[:upper:]')
    
    if [[ "$country" == "CN" ]] || [[ "$country" == "UNKNOWN" ]]; then
        log_warn "网络: 国内环境，启用镜像加速"
        IS_CN="true"
        
        # 优选 GitHub 代理
        local proxies=(
            "https://gh-proxy.org/"
            "https://cdn.gh-proxy.org/"
            "https://ghfast.top/"
            "https://mirror.ghproxy.com/"
        )
        for p in "${proxies[@]}"; do
            if curl -I -s --connect-timeout 3 "${p}https://github.com" >/dev/null 2>&1; then
                GH_PROXY="$p"
                log_info "GitHub 代理: $GH_PROXY"
                return 0
            fi
        done
        log_warn "未找到可用 GitHub 代理，将直连"
        GH_PROXY=""
    else
        log_info "网络: 海外环境，直连"
        IS_CN="false"
        GH_PROXY=""
    fi
}