# K3s Installer v2.0

针对国内环境优化的 K3s 自动安装脚本。模块化重构，支持可选组件一键安装。

## 核心特性

- **国内优选**: 并行测试所有镜像源 TTFB，动态生成最优 `registries.yaml`
- **自适应资源预留**: 根据实际 CPU/内存自动调整预留策略
  - ≤2C4G 小节点: 最小预留，避免 k3s 饿死
  - 4C8G 中节点: 标准预留
  - ≥8C16G 大节点: 生产级预留
- **模块化设计**: 环境检测、镜像优选、配置生成、安装逻辑分离
- **安全并发**: 使用 `flock` 避免测速进程写竞争
- **生产就绪**: 支持 Helm、MetalLB、Ingress-NGINX、Longhorn 一键安装
- **完整卸载**: `uninstall.sh` 清理 K3s + 组件 + 网络残留
- **Dry Run**: `--dry-run` 只测速不安装

## 快速开始

```bash
# 基础安装
curl -sfL https://raw.githubusercontent.com/weix2026/k3s-installer/main/install.sh | sudo bash

# 全量安装 (含 Helm + MetalLB + Ingress + Longhorn)
curl -sfL ... | sudo bash -s -- --with-all
```

## 用法

```bash
./install.sh [选项]

选项:
  --dry-run          只测速，不安装
  --with-helm        安装 Helm
  --with-metallb     安装 MetalLB (替代 K3s 内置 ServiceLB)
  --with-ingress     安装 Ingress-NGINX (替代 Traefik)
  --with-longhorn    安装 Longhorn 存储
  --with-all         安装所有可选组件
```

## 目录结构

```
k3s-installer/
├── install.sh              # 主入口
├── uninstall.sh            # 完整卸载
├── lib/
│   ├── utils.sh            # 公共函数
│   ├── env-check.sh        # 环境探测 (OS/资源/网络)
│   ├── mirror-select.sh    # 镜像源测速优选
│   ├── config-gen.sh       # 配置生成
│   └── k3s-install.sh      # K3s 安装逻辑
├── extras/
│   ├── install-helm.sh     # Helm
│   ├── install-metallb.sh  # MetalLB
│   ├── install-ingress.sh  # Ingress-NGINX
│   └── install-longhorn.sh # Longhorn
└── mirrors/
    ├── docker.txt
    ├── quay.txt
    ├── gcr.txt
    ├── ghcr.txt
    ├── k8s.txt
    └── k8s-gcr.txt
```

## 可选组件说明

| 组件 | 作用 | 推荐场景 |
|------|------|----------|
| Helm | K8s 包管理器 | 必装，所有后续组件依赖 |
| MetalLB | 裸金属 LoadBalancer | 无云 LB 时需要 |
| Ingress-NGINX | 入站流量控制器 | 替代 Traefik，社区更成熟 |
| Longhorn | 分布式块存储 | 需要 PVC 持久化时 |

## 镜像源维护

镜像源列表位于 `mirrors/*.txt`，**手动维护**，定期更新失效源。不内置自动删除机制。

## 卸载

```bash
./uninstall.sh
# 或跳过确认
./uninstall.sh --force
```

## License

MIT - weix2026
