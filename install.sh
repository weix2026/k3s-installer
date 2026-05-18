#!/bin/bash
# =============================================================================
# k3s-installer v2.0 - 模块化重构版
# Power by @weix2026 && OpenClaw
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="$SCRIPT_DIR/lib"
EXTRAS_DIR="$SCRIPT_DIR/extras"
MIRRORS_DIR="$SCRIPT_DIR/mirrors"

# 加载公共库
source "$LIB_DIR/utils.sh"
source "$LIB_DIR/env-check.sh"
source "$LIB_DIR/mirror-select.sh"
source "$LIB_DIR/config-gen.sh"
source "$LIB_DIR/k3s-install.sh"

# 解析命令行参数
DRY_RUN=false
INSTALL_EXTRAS=()
SKIP_INSTALL=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --with-helm)
            INSTALL_EXTRAS+=("helm")
            shift
            ;;
        --with-metallb)
            INSTALL_EXTRAS+=("metallb")
            shift
            ;;
        --with-ingress)
            INSTALL_EXTRAS+=("ingress")
            shift
            ;;
        --with-longhorn)
            INSTALL_EXTRAS+=("longhorn")
            shift
            ;;
        --with-all)
            INSTALL_EXTRAS+=("helm" "metallb" "ingress" "longhorn")
            shift
            ;;
        --help|-h)
            show_help
            exit 0
            ;;
        *)
            log_warn "未知参数: $1"
            shift
            ;;
    esac
done

# 主流程
log_info "🚀 k3s-installer v2.0 启动"
log_info "工作目录: $SCRIPT_DIR"

check_root
detect_os
detect_resources
detect_network

if [[ "$DRY_RUN" == true ]]; then
    log_warn "🏃 DRY RUN 模式 - 只测速，不安装"
    select_mirrors
    show_mirror_report
    log_info "测速完成，如需安装请去掉 --dry-run"
    exit 0
fi

# 生成配置
select_mirrors
generate_registries_yaml
generate_k3s_config

# 安装 K3s
install_k3s

# 验证安装
verify_k3s

# 安装可选组件 - 根据节点等级自动跳过重型组件
if [[ "$NODE_PROFILE" == "tiny" ]] || [[ "$NODE_PROFILE" == "minimal" ]]; then
    log_warn "轻量节点 (${NODE_PROFILE}) - 自动跳过重型组件"
    
    local filtered_extras=()
    for extra in "${INSTALL_EXTRAS[@]}"; do
        case $extra in
            longhorn)
                log_warn "  跳过 Longhorn (存储组件对 ${NODE_PROFILE} 过重)"
                ;;
            metallb)
                if [[ "$NODE_PROFILE" == "tiny" ]]; then
                    log_warn "  跳过 MetalLB (tiny 节点不需要 LB)"
                else
                    filtered_extras+=("$extra")
                fi
                ;;
            *)
                filtered_extras+=("$extra")
                ;;
        esac
    done
    INSTALL_EXTRAS=("${filtered_extras[@]}")
fi

# 安装可选组件
for extra in "${INSTALL_EXTRAS[@]}"; do
    case $extra in
        helm)
            log_info "安装 Helm..."
            bash "$EXTRAS_DIR/install-helm.sh"
            ;;
        metallb)
            log_info "安装 MetalLB..."
            bash "$EXTRAS_DIR/install-metallb.sh"
            ;;
        ingress)
            log_info "安装 Ingress-NGINX..."
            bash "$EXTRAS_DIR/install-ingress.sh"
            ;;
        longhorn)
            log_info "安装 Longhorn..."
            bash "$EXTRAS_DIR/install-longhorn.sh"
            ;;
    esac
done

log_info "✅ 全部完成！"
log_info "K3s 节点状态: kubectl get nodes"
log_info "系统 pod 状态: kubectl get pods -A"
