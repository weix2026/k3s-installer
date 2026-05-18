#!/bin/bash
# =============================================================================
# config-gen.sh - 生成 registries.yaml 和 k3s config.yaml
# =============================================================================

K3S_CONFIG_DIR="/etc/rancher/k3s"

generate_registries_yaml() {
    log_step "生成 registries.yaml"
    
    mkdir -p "$K3S_CONFIG_DIR"
    
    local output="$K3S_CONFIG_DIR/registries.yaml"
    
    {
        echo "mirrors:"
        for type in "docker" "quay" "gcr" "ghcr" "k8s" "k8s-gcr"; do
            local key="${REG_MAP[$type]}"
            local mirror="${BEST_MIRRORS[$type]}"
            
            [[ -z "$mirror" ]] && continue
            
            echo "  \"$key\":"
            echo "    endpoint:"
            
            # 前3个最快的 + 原始源作为兜底
            local top3
            top3=$(grep "^$type " "$TEMP_RESULT" 2>/dev/null | sort -n -k2 | awk '{print $3}' | head -n3)
            
            if [[ -n "$top3" ]]; then
                for s in $top3; do
                    echo "      - \"https://$s\""
                done
            else
                # 使用列表前3个作为兜底
                local fallback
                fallback=$(grep -v '^#' "$MIRRORS_DIR/${type}.txt" 2>/dev/null | head -n3)
                for s in $fallback; do
                    echo "      - \"https://$s\""
                done
            fi
            
            # 始终添加原始源兜底
            if [[ "$key" != "$mirror" ]]; then
                echo "      - \"https://$key\""
            fi
        done
    } > "$output"
    
    log_info "registries.yaml 生成完成: $output"
    
    if [[ "${VERBOSE:-}" == "1" ]]; then
        echo "---"
        cat "$output"
        echo "---"
    fi
}

generate_k3s_config() {
    log_step "生成 k3s config.yaml"
    
    mkdir -p "$K3S_CONFIG_DIR"
    
    local hostname
    hostname=$(hostname)
    local node_ip
    node_ip=$(hostname -I | awk '{print $1}')
    
    local output="$K3S_CONFIG_DIR/config.yaml"
    
    {
        echo "node-name: \"$hostname\""
        echo "node-ip: \"$node_ip\""
        echo "write-kubeconfig-mode: \"644\""
        echo "kubelet-arg:"
        echo "  - \"system-reserved=cpu=${CPU_RESERVED},memory=${MEM_RESERVED}\""
        echo "  - \"kube-reserved=cpu=${KUBE_RESERVED_CPU},memory=${KUBE_RESERVED_MEM}\""
        echo "  - \"eviction-hard=memory.available<${TOTAL_MEM_MB/4}Mi,nodefs.available<10%\""
        echo "  - \"max-pods=110\""
        
        # 国内环境额外优化
        if [[ "$IS_CN" == "true" ]]; then
            echo "  - \"image-gc-high-threshold=85\""
            echo "  - \"image-gc-low-threshold=80\""
        fi
        
        # 小节点额外优化
        if [[ $CPU_CORES -le 2 ]]; then
            echo "  - \"pods-per-core=20\""
        fi
        
        echo "disable:"
        echo "  - traefik"
        echo "  - servicelb"
    } > "$output"
    
    log_info "config.yaml 生成完成: $output"
    log_info "节点名: $hostname, IP: $node_ip"
}
