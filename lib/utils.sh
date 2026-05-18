#!/bin/bash
# =============================================================================
# utils.sh - 公共函数与日志工具
# =============================================================================

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

log_info()  { echo -e "${GREEN}[✓]${NC} $*"; }
log_warn()  { echo -e "${YELLOW}[!]${NC} $*"; }
log_error() { echo -e "${RED}[✗]${NC} $*"; }
log_step()  { echo -e "\n${BLUE}=== $* ===${NC}"; }
log_debug() { echo -e "${CYAN}[*]${NC} $*"; }

# 检查 root 权限
check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "需要 root 权限运行"
        exit 1
    fi
}

# 安全并发写入 - 使用 flock 避免竞争
safe_append() {
    local file="$1"
    local content="$2"
    (
        flock -x 200
        echo "$content" >> "$file"
    ) 200>"${file}.lock"
}

# 带重试的 curl
curl_retry() {
    local url="$1"
    local output="$2"
    local max_retry=3
    local retry=0
    while [[ $retry -lt $max_retry ]]; do
        if curl -sfL --connect-timeout 5 "$url" -o "$output" 2>/dev/null; then
            return 0
        fi
        retry=$((retry + 1))
        log_warn "下载失败，重试 $retry/$max_retry: $url"
        sleep 1
    done
    return 1
}

show_help() {
    cat <<'EOF'
k3s-installer v2.0

用法: ./install.sh [选项]

选项:
  --dry-run          只测速，不安装
  --with-helm        安装 Helm
  --with-metallb     安装 MetalLB (替代 K3s 内置 ServiceLB)
  --with-ingress     安装 Ingress-NGINX (替代 Traefik)
  --with-longhorn    安装 Longhorn 存储
  --with-all         安装所有可选组件
  --help, -h         显示帮助

示例:
  ./install.sh                          # 基础安装
  ./install.sh --with-all               # 全量安装
  ./install.sh --dry-run                # 仅测速
  ./install.sh --with-helm --with-ingress # 基础 + Helm + Ingress
EOF
}
