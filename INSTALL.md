# 安装与运行

本指南从干净的 Linux 主机开始，按顺序准备 BrainAFK SDK、OpenCode、xiaoO、双 slot 环境并运行 PoC task。SDK 和 agent CLI 运行在主机上；QEMU guest 由示例的 SSH Docker 容器托管。

## 主机依赖

需要 Linux x86_64、glibc 2.34 或更新版本、Python 3.12 或更新版本、`venv`、Docker Engine 和 Docker Compose v2。安装 OpenCode 时另需 Node.js 18 或更新版本和 npm；xiaoO-only 安装不需要 Node.js/npm。示例脚本还使用 `bash`、`git`、`jq`、`xz`、`cpio`、`ssh`、`scp`、`ssh-keygen`、`ssh-keyscan`、`sha256sum`、`tar` 和常见 GNU 工具。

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

当前 BrainAFK wheel 要求 Python `>=3.12`，支持 `opencode` 和 `xiaoo` provider。OpenCode 使用 `opencode-ai@1.18.5`，与 `brainafk_scheduler` 的 SDK worker 配置一致。仓库同时提供官方 xiaoO `v0.3.0` Linux x86_64 CLI；该版本支持模型请求头，满足 `--llm-header` 的运行要求。

## 安装 SDK 与 agent CLI

从仓库根目录运行：

```bash
./scripts/install.sh
```

脚本会在仓库根目录创建 `.venv` 并安装 `resources/brainafk-*.whl` 及其 Python 依赖。默认同时安装 OpenCode 和 xiaoO；也可用 `./scripts/install.sh --provider xiaoo` 或 `./scripts/install.sh --provider opencode` 只安装一种。xiaoO-only 不要求 Node.js 和 npm。脚本不会改动系统 Python 或 npm 全局目录。

pip 和 npm 使用各自配置的包源。需要指定内网源时：

```bash
PIP_INDEX_URL=http://<内网-pypi-源>/simple \
PIP_TRUSTED_HOST=<内网-pypi-源主机名> \
NPM_REGISTRY=http://<内网-npm-源>/ \
./scripts/install.sh --provider both
```

默认 npm registry 沿用 scheduler worker 的配置 `http://mirrors.tools.huawei.com/npm`。两个 CLI 都由 SDK 启动，不需要安装到 QEMU guest 或 SSH 容器中。xiaoO 的来源和校验值见 `resources/cli/xiaoo/linux-x86_64/README.md`。

## 准备双 slot 环境

先确保 Docker daemon 已启动，当前用户可运行 `docker info` 和 `docker compose`。仓库提供 amd64 Debian base image；若目标 Docker 主机不能从镜像仓库取得它，在仓库根目录导入：

```bash
docker load -i resources/base-images/debian-bookworm-slim-amd64.tar
```

然后进入示例目录。SDK 与 Docker 主机在同一台机器时（最常见），直接运行：

```bash
cd examples/linux-kernel-misc-driver
./scripts/setup-devices.sh
```

setup 默认把 `POCENV_PUBLIC_HOST` 设为 `127.0.0.1`；这个值只用于写入
`slots/slots.jsonl` 的 SSH endpoint，不是模型 URL。只有 SDK/agent 运行在另一台机器或另一个
容器里时，才需要改成那台机器能访问的 Docker 主机 IP 或 DNS：

```bash
POCENV_PUBLIC_HOST=<SDK执行主机可访问的IP或DNS> ./scripts/setup-devices.sh
```

Docker 发布端口默认监听 `0.0.0.0`；如果只允许本机访问，可显式设置
`POCENV_BIND_HOST=127.0.0.1`。内部 apt 源通过 build 参数传给 Dockerfile：

```bash
DEBIAN_APT_MIRROR=http://<内网-debian-源>/debian \
DEBIAN_SECURITY_APT_MIRROR=http://<内网-debian-security-源>/debian-security \
./scripts/setup-devices.sh
```

如果以 root 运行 setup，脚本会把容器内 `pocenv` 用户映射到 UID/GID `1000`，并自动
`chown` 生成的 `artifacts/slots`，不需要手动设置 `POCENV_UID`/`POCENV_GID`。SDK 也使用同一
用户运行即可。

如果同一个 Debian 源同时提供 updates 和 security suite，`DEBIAN_SECURITY_APT_MIRROR` 可与 `DEBIAN_APT_MIRROR` 相同。setup 会启动 SSH 主机容器、创建两个 QEMU slot，并生成 `slots/slots.jsonl`、SSH 凭据和恢复包。每次在新主机部署都应重新运行 setup，以生成匹配该 SSH endpoint 的 inventory 和凭据。

检查 inventory 和 guest：

```bash
./scripts/check-deps.sh
./scripts/validate-example.sh
SLOT_ID=qemu-kasan-slot-1 ./scripts/smoke-test.sh
```

## 运行 PoC task

### URL 怎么选

| 变量 | 作用 | 默认/建议 |
| --- | --- | --- |
| `POCENV_PUBLIC_HOST` | 写入 `slots/slots.jsonl` 的 SSH 地址，Agent 通过它连 Docker 主机 | SDK 与 Docker 主机同机时用默认 `127.0.0.1`；跨机才需要改 |
| `POCENV_BIND_HOST` | Docker 发布 SSH 端口的 bind 地址 | 默认 `0.0.0.0`；仅本机可设 `127.0.0.1` |
| `LLM_URL` | 模型网关 base URL | SDK 和网关同机时可用 `http://127.0.0.1:<port>/v1`；没有内置默认，必须显式设置 |
| `LLM_KEY` / `LLM_MODEL` | 模型鉴权和模型名 | 按网关提供 |

`POCENV_PUBLIC_HOST` 和 `LLM_URL` 是两件事：前者是 Agent 访问 QEMU slot 的 SSH 入口，后者是
Agent 访问模型网关的地址。两者都在同一台机器时都可以用 `127.0.0.1`；跨机器时分别改成目标
机器能访问的地址。

在示例目录运行 SDK。先设置 `LLM_URL`、`LLM_KEY` 和 `LLM_MODEL` 为可用配置。使用 OpenCode：

```bash
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-task \
  --llm-provider opencode \
  --llm-url "$LLM_URL" \
  --llm-key "$LLM_KEY" \
  --llm-model "$LLM_MODEL"
```

使用 xiaoO 时只需替换 provider：

```bash
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-task-xiaoo \
  --llm-provider xiaoo \
  --llm-url "$LLM_URL" \
  --llm-key "$LLM_KEY" \
  --llm-model "$LLM_MODEL"
```

如果模型网关要求额外请求头，用 `--llm-header` 传入（可重复）。推荐把实际密钥放在环境变量中，
配置里只写 `{env:VAR}` 引用：

```bash
export CODEHUB_TOKEN='<customer-token>'
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-task-headers \
  --llm-provider opencode \
  --llm-url "$LLM_URL" \
  --llm-key "$LLM_KEY" \
  --llm-model "$LLM_MODEL" \
  --llm-header 'X-Codehub={env:CODEHUB_TOKEN}'
```

`--llm-header` 对 `opencode` 和 `xiaoo` 都生效；xiaoO 的自定义请求头要求对应 provider 是
OpenAI-compatible。内置的 `x-engine-task-id` / `x-engine-task-type` 由 SDK 自动发送，
不能通过 `--llm-header` 覆盖。

透传路径是：

```text
--llm-header NAME=VALUE
  -> LLMConfig.headers
  -> ScanProviderProfile.headers
  -> OpenCode options.headers / xiaoO [llm.request_header_env]
```

`{env:VAR}` 必须在启动 runner 的 shell 中 `export`；runner 不会读取 `.env` 文件。字面量也可以，
但会出现在命令行历史里。

## 查看 Agent 进度

任务启动后，runner 会打印一条 `inspect:` 命令。也可以另开终端手动查看：

```bash
python3 scripts/inspect-poc-progress.py \
  --root-dir /tmp/brainafk-poc-task \
  --watch
```

它会自动定位当前任务的 OpenCode SQLite 库（通常在
`/tmp/brainafk-poc-tools-*/opencode/.local/share/opencode/opencode.db`），显示：

- session、token 计数
- 最近的 reasoning / text / tool 事件
- tool 名称、状态和输入摘要
- step 完成情况

任务结束后临时 OpenCode home 会被清理，此时脚本会自动回退到 SDK 持久化的
`agent_logs/<phase>/*.jsonl`，仍可回看完整对话。需要保留运行中的原始 DB 时：

```bash
python3 scripts/inspect-poc-progress.py \
  --root-dir /tmp/brainafk-poc-task \
  --snapshot /tmp/poc-opencode.db
```

之后可以用 `--db /tmp/poc-opencode.db` 查看快照。脚本只读，不会修改任务状态。

`run-poc-task.sh` 自动使用 `.venv/bin/python`，并按 `--llm-provider` 检查对应 CLI。执行器根据 `slots/slots.jsonl` 租用 slot；该文件由 setup 生成，不需要手工编写。

停止示例环境：

```bash
./scripts/teardown-devices.sh
```
