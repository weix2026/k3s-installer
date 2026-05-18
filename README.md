# K3s Installer v2.0

针对国内环境优化的 K3s 自动安装脚本。模块化重构，支持可选组件一键安装。

## 核心特性

- **国内优选**: 并行测试所有镜像源 TTFB，动态生成最优 `registries.yaml`
- **五级节点分级**: 自动检测资源配置，按需分配最优策略
  - **edge (2C2G-2C4G)**: 🌿 轻量线上/边缘节点，线上环境基准线。能跑 3-5 个轻量 pod
  - **minimal (4C4G-4C8G)**: 🐢 小生产节点，1-2 个中度应用
  - **small (4C8G-8C8G)**: ⚡ 标准轻量生产
  - **standard (8C16G)**: 🚀 标准生产
  - **production (16C32G+)**: 🔥 大规模生产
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

| 组件 | 作用 | 推荐场景 | minimal (2C2G) 兼容性 |
|------|------|----------|----------------------|
| Helm | K8s 包管理器 | 必装 | ✅ 可装 |
| MetalLB | 裸金属 LoadBalancer | 无云 LB 时需要 | ✅ 可装 |
| Ingress-NGINX | 入站流量控制器 | 替代 Traefik | ✅ 可装 |
| Longhorn | 分布式块存储 | 需要 PVC 持久化时 | ❌ 自动跳过 (资源不足) |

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
