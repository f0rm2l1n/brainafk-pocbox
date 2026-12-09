# 环境与示例依赖清单（含内网源配置说明）

本文档汇总本仓库底座（`scripts/install.sh`）以及各 `examples/` 所需的系统包、语言包、容器基础镜像、Git 仓库和离线资产，方便在内网环境提前配置 APT / PyPI / npm / Git 镜像源或离线缓存。

---

## 1. 底座与 Runner 公共依赖（`./scripts/install.sh`）

### 宿主机命令与系统包
- **必需**：`python3`（`>= 3.12`）、`python3-venv`、`xz`、`sha256sum`
- **使用 `--provider opencode` 或 `both` 时额外需要**：`nodejs`（`>= 18`）、`npm`
- **仅内网离线使用 `--provider xiaoo` 时**：无需 Node.js / npm（直接解压仓库自带的 `resources/cli/xiaoo/linux-x86_64/xiaoo-v0.3.0.xz`，仅支持 Linux x86_64）

### 包管理器与镜像源变量
| 依赖类型 | 安装内容 | 内网源配置方式 |
| --- | --- | --- |
| Python (pip) | `resources/brainafk-*.whl` 及其传递依赖 | 设置 `PIP_INDEX_URL=<内网 PyPI 源>`；若使用自签名/HTTP 源，可配合 `PIP_TRUSTED_HOST=<host>`（`scripts/install.sh` 会自动透传 `--trusted-host`） |
| Node.js (npm) | `opencode-ai@1.18.5`（可通过 `OPENCODE_VERSION` 覆盖） | 设置 `NPM_REGISTRY=<内网 npm 源>`（当前脚本默认值：`http://mirrors.tools.huawei.com/npm`） |

示例：

```bash
PIP_INDEX_URL=http://mirrors.example.internal/pypi/simple \
PIP_TRUSTED_HOST=mirrors.example.internal \
NPM_REGISTRY=http://mirrors.example.internal/npm \
  ./scripts/install.sh
```

---

## 2. 示例 1：`examples/civetweb-shared-lib`（用户态 `.so` + ASan）

无需 Docker、无需 QEMU、无需外网 Git 仓库（CivetWeb 源码已自包含在 `examples/civetweb-shared-lib/src/` 与 `include/`）。

### 宿主机必需依赖
- **命令**：`gcc`（需包含 ASan 运行库 `libasan`）、`make`、`jq`
- **C 库头文件**：`zlib` 开发包、`glibc`/`pthread`/`dl` 开发头文件
  - Debian / Ubuntu：`build-essential gcc make jq zlib1g-dev`
  - openEuler / RHEL / Fedora：`gcc make jq zlib-devel`

---

## 3. 示例 2：`examples/openeuler-urma-umdk-qemu`（openEuler OLK-6.6 ARM64 + UMDK 混合环境）

### 3.1 宿主机直接运行（已有预构建资产时）
运行 `scripts/setup-devices.sh`、`scripts/smoke-test.sh` 和双槽 QEMU 池需要：
- **必需命令**：`qemu-system-aarch64`、`aarch64-linux-gnu-gcc`、`make`、`jq`、`cpio`
- **解包 `.tar.zst` 资产时额外需要**：`tar`、`zstd`
- **使用容器重编 `.ko` 或从源码构建时额外需要**：`docker`

Debian / Ubuntu 宿主机参考安装包：

```bash
sudo apt-get install -y qemu-system-arm gcc-aarch64-linux-gnu make jq cpio zstd docker.io
```

### 3.2 Builder 容器镜像（`runtime/builder/Dockerfile`）
镜像标签为 `openeuler-urma-builder:latest`，基于 `ubuntu:24.04`，启用了 `amd64` + `arm64` 双架构 APT 源。

- **基础镜像**：`ubuntu:24.04`（内网需提前同步或修改 `Dockerfile` 中的 `FROM`）
- **APT 镜像源构建参数**：
  - `BRAINAFK_APT_UBUNTU`：替换 `archive.ubuntu.com/ubuntu` 与 `security.ubuntu.com/ubuntu`（`amd64`）
  - `BRAINAFK_APT_UBUNTU_PORTS`：替换 `ports.ubuntu.com/ubuntu-ports/`（`arm64`）

构建示例：

```bash
docker build \
  --build-arg BRAINAFK_APT_UBUNTU=http://mirrors.example.internal/ubuntu \
  --build-arg BRAINAFK_APT_UBUNTU_PORTS=http://mirrors.example.internal/ubuntu-ports \
  -t openeuler-urma-builder:latest \
  examples/openeuler-urma-umdk-qemu/runtime/builder
```

`Dockerfile` 内安装的 APT 包清单：
- **通用与交叉构建工具（amd64）**：`bc`、`bison`、`build-essential`、`ca-certificates`、`cmake`、`cpio`、`file`、`flex`、`gcc-aarch64-linux-gnu`、`g++-aarch64-linux-gnu`、`git`、`jq`、`kmod`、`make`、`ninja-build`、`pkg-config`、`python3`、`qemu-system-arm`、`rsync`、`xz-utils`
- **内核与用户态构建头文件（amd64）**：`libglib2.0-dev`、`libkeyutils-dev`、`libelf-dev`、`libnl-3-dev`、`libnl-genl-3-dev`、`libssl-dev`、`libsystemd-dev`、`zlib1g-dev`
- **ARM64 运行/交叉链接库（`:arm64`）**：`libc6:arm64`、`libc6-dev:arm64`、`libgcc-s1:arm64`、`libglib2.0-0t64:arm64`、`libkeyutils1:arm64`、`libnl-3-200:arm64`、`libnl-3-dev:arm64`、`libnl-genl-3-200:arm64`、`libnl-genl-3-dev:arm64`、`libssl3t64:arm64`、`libstdc++6:arm64`、`libsystemd0:arm64`

### 3.3 从源码构建（`scripts/build-from-source.sh`）所需源码仓库
大体积源码不会提交进本仓库，默认从以下 Git 地址浅克隆；内网可通过环境变量指向内部镜像或本地目录：

| 组件 | 默认 Git 地址 / 分支 | 环境变量覆盖 |
| --- | --- | --- |
| openEuler 内核 | `https://gitee.com/openeuler/kernel.git`（分支 `OLK-6.6`） | `OLK_GIT_URL`、`OLK_GIT_BRANCH`；已有本地仓库可直接指定 `OLK_REPO_PATH` |
| UMDK | `https://atomgit.com/openeuler/umdk.git`（分支 `master`） | `UMDK_GIT_URL`、`UMDK_GIT_BRANCH`；已有本地仓库可直接指定 `UMDK_REPO_PATH` |

如果内网已提前准备好预构建运行时资产，可直接跳过 `build-from-source.sh`，通过以下变量运行 `scripts/setup-devices.sh`：
- `URMA_BASE_RUNTIME_DIR`（及可选 `URMA_OVERLAY_RUNTIME_DIR`）
- 或 `UMDK_URMA_ASSET_ARCHIVE_PATH=/path/to/umdk-urma-overlay-min-test-assets.tar.zst`
