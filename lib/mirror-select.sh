#!/bin/bash
# =============================================================================
# mirror-select.sh - 镜像源测速与优选
# =============================================================================

MIRROR_DIR=""
TEMP_RESULT=""
MIRRORS_DIR=""

# 镜像源注册表
declare -A REG_MAP=(
    ["docker"]="docker.io"
    ["quay"]="quay.io"
    ["gcr"]="gcr.io"
    ["k8s"]="registry.k8s.io"
    ["k8s-gcr"]="registry.k8s.io"  # k8s.gcr.io 已废弃
    ["ghcr"]="ghcr.io"
)

declare -A REG_TYPE_LABELS=(
    ["docker"]="Docker Hub"
    ["quay"]="Quay.io"
    ["gcr"]="GCR"
    ["k8s"]="K8s Registry"
    ["k8s-gcr"]="K8s GCR (已废弃)"
    ["ghcr"]="GHCR"
)

# 初始化
declare -A BEST_MIRRORS
declare -A BEST_TIMES

# 测速单个镜像源
check_mirror_speed() {
    local type="$1"
    local url="$2"
    local result_file="$3"
    
    # 获取首字节时间，Registry 常见 401 也算成功
    local http_info
    http_info=$(curl -o /dev/null -s -I -w "%{http_code} %{time_starttransfer}" \
        --connect-timeout 3 "https://$url/v2/" 2>/dev/null || echo "000 999")
    
    local code=$(echo "$http_info" | awk '{print $1}')
    local time=$(echo "$http_info" | awk '{print $2}')
    
    if [[ "$code" == "200" ]] || [[ "$code" == "401" ]]; then
        # 使用 awk 替代 bc，避免依赖问题
        local is_valid
        is_valid=$(awk -v t="$time" 'BEGIN { if(t > 0 && t < 30) print 1; else print 0 }')
        if [[ "$is_valid" == "1" ]]; then
            safe_append "$result_file" "$type $time $url"
        fi
    fi
}

# 执行测速优选
select_mirrors() {
    log_step "镜像源测速优选"
    
    MIRROR_DIR=$(mktemp -d)
    TEMP_RESULT=$(mktemp)
    
    # 清理临时文件
    trap "rm -rf $MIRROR_DIR $TEMP_RESULT ${TEMP_RESULT}.lock" EXIT
    
    local max_concurrent=20
    local running=0
    
    for type in "${!REG_MAP[@]}"; do
        local mirror_file="$MIRRORS_DIR/${type}.txt"
        
        if [[ ! -f "$mirror_file" ]]; then
            log_warn "缺少镜像源列表: $mirror_file"
            continue
        fi
        
        log_info "测速 ${REG_TYPE_LABELS[$type]} (${type})..."
        
        while read -r url; do
            [[ -z "$url" ]] && continue
            [[ "$url" =~ ^# ]] && continue
            
            check_mirror_speed "$type" "$url" "$TEMP_RESULT" &
            running=$((running + 1))
            
            if [[ $running -ge $max_concurrent ]]; then
                wait -n 2>/dev/null || wait
                running=$((running - 1))
            fi
        done < "$mirror_file"
    done
    
    wait
    log_info "测速完成，正在分析结果..."
    
    # 分析结果
    for type in "${!REG_MAP[@]}"; do
        local best
        best=$(grep "^$type " "$TEMP_RESULT" 2>/dev/null | sort -n -k2 | head -n1)
        
        if [[ -n "$best" ]]; then
            local best_time=$(echo "$best" | awk '{print $2}')
            local best_url=$(echo "$best" | awk '{print $3}')
            BEST_MIRRORS["$type"]="$best_url"
            BEST_TIMES["$type"]="$best_time"
            log_info "  ${REG_TYPE_LABELS[$type]}: ${best_url} (${best_time}s)"
        else
            log_warn "  ${REG_TYPE_LABELS[$type]}: 无可用镜像源，将使用默认"
            # 从列表取第一个作为 fallback
            local fallback
            fallback=$(grep -v '^#' "$MIRRORS_DIR/${type}.txt" 2>/dev/null | head -n1)
            BEST_MIRRORS["$type"]="${fallback:-registry-1.docker.io}"
            BEST_TIMES["$type"]="N/A"
        fi
    done
}

# 显示测速报告
show_mirror_report() {
    log_step "镜像源测速报告"
    printf "%-15s %-12s %-40s\n" "类型" "延迟" "优选源"
    printf "%-15s %-12s %-40s\n" "---" "---" "---"
    for type in "${!BEST_MIRRORS[@]}"; do
        printf "%-15s %-12s %-40s\n" "${REG_TYPE_LABELS[$type]}" "${BEST_TIMES[$type]:-N/A}s" "${BEST_MIRRORS[$type]}"
    done
}