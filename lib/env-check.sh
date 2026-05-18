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
NODE_PROFILE=""  # edge / minimal / small / standard / production

# 节点配置预设
# 2C2G 是线上环境基准线，不是演示机
declare -A PROFILE_CONFIGS=(
    # edge (2C2G-2C4G): 轻量线上/边缘节点
    # 能跑 3-5 个轻量 pod + openclaw/kimi-cli 级别负载
    ["edge_system_cpu"]="100m"
    ["edge_system_mem"]="256Mi"
    ["edge_kube_cpu"]="100m"
    ["edge_kube_mem"]="256Mi"
    ["edge_max_pods"]="50"
    ["edge_pods_per_core"]="25"
    ["edge_eviction_hard"]="memory.available<<128Mi,nodefs.available<<5%"
    ["edge_disable"]="traefik,servicelb"
    ["edge_k3s_args"]=""
    ["edge_kubelet_extra"]=""
    ["edge_warning"]="false"
    
    # minimal (4C4G-4C8G): 小生产
    ["minimal_system_cpu"]="200m"
    ["minimal_system_mem"]="512Mi"
    ["minimal_kube_cpu"]="200m"
    ["minimal_kube_mem"]="512Mi"
    ["minimal_max_pods"]="80"
    ["minimal_pods_per_core"]="25"
    ["minimal_eviction_hard"]="memory.available<<256Mi,nodefs.available<<8%"
    ["minimal_disable"]="traefik,servicelb"
    ["minimal_k3s_args"]=""
    ["minimal_kubelet_extra"]=""
    ["minimal_warning"]="false"
    
    # small (4C8G-8C8G): 标准轻量生产
    ["small_system_cpu"]="500m"
    ["small_system_mem"]="1Gi"
    ["small_kube_cpu"]="200m"
    ["small_kube_mem"]="512Mi"
    ["small_max_pods"]="110"
    ["small_pods_per_core"]="25"
    ["small_eviction_hard"]="memory.available<<512Mi,nodefs.available<<10%"
    ["small_disable"]="traefik,servicelb"
    ["small_k3s_args"]=""
    ["small_kubelet_extra"]=""
    ["small_warning"]="false"
    
    # standard (8C16G): 标准生产
    ["standard_system_cpu"]="1000m"
    ["standard_system_mem"]="2Gi"
    ["standard_kube_cpu"]="500m"
    ["standard_kube_mem"]="1Gi"
    ["standard_max_pods"]="110"
    ["standard_pods_per_core"]="30"
    ["standard_eviction_hard"]="memory.available<<1Gi,nodefs.available<<10%"
    ["standard_disable"]="traefik,servicelb"
    ["standard_k3s_args"]=""
    ["standard_kubelet_extra"]=""
    ["standard_warning"]="false"
    
    # production (16C32G+): 大规模生产
    ["production_system_cpu"]="2000m"
    ["production_system_mem"]="4Gi"
    ["production_kube_cpu"]="1000m"
    ["production_kube_mem"]="2Gi"
    ["production_max_pods"]="250"
    ["production_pods_per_core"]="30"
    ["production_eviction_hard"]="memory.available<<2Gi,nodefs.available<<10%"
    ["production_disable"]="traefik,servicelb"
    ["production_k3s_args"]=""
    ["production_kubelet_extra"]=""
    ["production_warning"]="false"
)

# 获取配置值
profile_cfg() {
    local key="${NODE_PROFILE}_${1}"
    echo "${PROFILE_CONFIGS[$key]:-}"
}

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
    
    # 检测系统资源 - 自适应预留与分级策略
# 2C2G 是线上环境基准线，不是什么演示机
detect_resources() {
    CPU_CORES=$(nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo)
    TOTAL_MEM_MB=$(free -m | awk '/^Mem:/ {print $2}')
    
    log_info "CPU: ${CPU_CORES} 核, 内存: ${TOTAL_MEM_MB}MB"
    
    # 节点分级
    # edge:      2C2G-2C4G —— 轻量线上/边缘节点
    #            跑 3-5 个轻量 pod + openclaw/kimi-cli 级别负载
    # minimal:   4C4G-4C8G —— 小生产
    # small:     4C8G-8C8G —— 标准轻量
    # standard:  8C16G —— 标准生产
    # production: 16C32G+ —— 大规模
    
    if [[ $CPU_CORES -le 2 ]] && [[ $TOTAL_MEM_MB -le 4096 ]]; then
        NODE_PROFILE="edge"
        log_info "🌿 轻量节点 (2C2G-2C4G) - 线上环境基准线"
        
    elif [[ $CPU_CORES -le 4 ]] && [[ $TOTAL_MEM_MB -le 8192 ]]; then
        NODE_PROFILE="minimal"
        log_info "🐢 小生产节点 (4C4G-4C8G)"
        
    elif [[ $CPU_CORES -le 8 ]] && [[ $TOTAL_MEM_MB -le 16384 ]]; then
        NODE_PROFILE="small"
        log_info "⚡ 标准轻量节点 (4C8G-8C8G)"
        
    elif [[ $CPU_CORES -le 16 ]] && [[ $TOTAL_MEM_MB -le 32768 ]]; then
        NODE_PROFILE="standard"
        log_info "🚀 标准生产节点 (8C16G)"
        
    else
        NODE_PROFILE="production"
        log_info "🔥 大型生产节点 (16C32G+)"
    fi
    
    # 从配置表读取
    CPU_RESERVED=$(profile_cfg "system_cpu")
    MEM_RESERVED=$(profile_cfg "system_mem")
    KUBE_RESERVED_CPU=$(profile_cfg "kube_cpu")
    KUBE_RESERVED_MEM=$(profile_cfg "kube_mem")
    
    log_info "资源预留: system=${CPU_RESERVED}/${MEM_RESERVED}, kube=${KUBE_RESERVED_CPU}/${KUBE_RESERVED_MEM}"
    log_info "节点配置档: ${NODE_PROFILE}"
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