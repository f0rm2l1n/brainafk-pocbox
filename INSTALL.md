# 安装与运行

本指南从干净的 Linux 主机开始，按顺序准备 BrainAFK SDK、OpenCode、双 slot 环境并运行 PoC task。SDK 和 OpenCode 运行在主机上；QEMU guest 由示例的 SSH Docker 容器托管。

## 主机依赖

需要 Linux x86_64、Python 3.12 或更新版本、`venv`、Node.js 18 或更新版本、npm、Docker Engine 和 Docker Compose v2。示例脚本还使用 `bash`、`git`、`jq`、`xz`、`cpio`、`ssh`、`scp`、`ssh-keygen`、`ssh-keyscan`、`tar` 和常见 GNU 工具。

在 Debian/Ubuntu 上按发行版安装相应软件包。Ubuntu 24.04 的 Python 3 为 3.12；Debian Bookworm 自带 Python 3.11，需要从内部软件源安装 Python 3.12 或更新版本。

Ubuntu 24.04 可用以下命令安装基础工具：

```bash
sudo apt-get update
sudo apt-get install -y python3 python3-venv nodejs npm docker.io docker-compose-v2 \
  git jq xz-utils cpio openssh-client
```

确认工具可用：

```bash
python3 --version
node --version
npm --version
docker compose version
```

当前 BrainAFK wheel 要求 Python `>=3.12`。OpenCode 使用 `opencode-ai@1.18.5`，与 `brainafk_scheduler` 的 SDK worker 配置一致；worker 使用 Node 18.19.1 和 npm 9.2.0。

## 安装 SDK 与 OpenCode

从仓库根目录运行：

```bash
./scripts/install.sh
```

脚本会在仓库根目录创建 `.venv`，安装 `resources/brainafk-*.whl` 及其 Python 依赖，并通过 npm 将 OpenCode 安装到 `.local/opencode/`。脚本不会改动系统 Python 或 npm 全局目录。

pip 和 npm 使用各自配置的包源。需要指定内网源时：

```bash
PIP_INDEX_URL=http://<内网-pypi-源>/simple \
PIP_TRUSTED_HOST=<内网-pypi-源主机名> \
NPM_REGISTRY=http://<内网-npm-源>/ \
./scripts/install.sh
```

默认 npm registry 沿用 scheduler worker 的配置 `http://mirrors.tools.huawei.com/npm`。OpenCode CLI 由 SDK 启动，不需要安装到 QEMU guest 或 SSH 容器中。

## 准备双 slot 环境

先确保 Docker daemon 已启动，当前用户可运行 `docker info` 和 `docker compose`。仓库提供 amd64 Debian base image；若目标 Docker 主机不能从镜像仓库取得它，在仓库根目录导入：

```bash
docker load -i resources/base-images/debian-bookworm-slim-amd64.tar
```

然后进入示例目录。`POCENV_PUBLIC_HOST` 必须是 SDK 执行主机可以连接到的本机 IP 或 DNS。内部 apt 源通过 build 参数传给 Dockerfile：

```bash
cd examples/linux-kernel-misc-driver
POCENV_PUBLIC_HOST=<SDK执行主机可访问的IP或DNS> \
DEBIAN_APT_MIRROR=http://<内网-debian-源>/debian \
DEBIAN_SECURITY_APT_MIRROR=http://<内网-debian-security-源>/debian-security \
./scripts/setup-devices.sh
```

如果同一个 Debian 源同时提供 updates 和 security suite，`DEBIAN_SECURITY_APT_MIRROR` 可与 `DEBIAN_APT_MIRROR` 相同。setup 会启动 SSH 主机容器、创建两个 QEMU slot，并生成 `slots/slots.jsonl`、SSH 凭据和恢复包。每次在新主机部署都应重新运行 setup，以生成匹配该 SSH endpoint 的 inventory 和凭据。

检查 inventory 和 guest：

```bash
./scripts/check-deps.sh
./scripts/validate-example.sh
SLOT_ID=qemu-kasan-slot-1 ./scripts/smoke-test.sh
```

## 运行 PoC task

在示例目录运行 SDK。把 endpoint、key 和模型替换为可用的 LLM 配置：

```bash
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-task \
  --llm-provider opencode \
  --llm-url <LLM_URL> \
  --llm-key <LLM_KEY> \
  --llm-model <LLM_MODEL>
```

`run-poc-task.sh` 自动使用 `.venv/bin/python`，并将 `.local/opencode/bin` 加入 `PATH`。执行器根据 `slots/slots.jsonl` 租用 slot；该文件由 setup 生成，不需要手工编写。

停止示例环境：

```bash
./scripts/teardown-devices.sh
```
