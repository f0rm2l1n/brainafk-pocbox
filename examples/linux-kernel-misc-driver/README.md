# Linux Misc Driver PoC

这个示例用一份漏洞报告和一个 external bundle 跑通 standalone PoC SDK：Agent 编写并编译 C
PoC 为静态 ARM64 ELF，在 QEMU guest 中调用 misc ioctl，再通过完整内核串口日志分析漏洞模块
行为。目标内核启用了 KASAN，作为可用的内核诊断能力。

## 环境与输入

- 一台 Docker 容器提供 SSH 入口，内部运行两个独立 ARM64 QEMU guest。
- `slots/slots.jsonl` 有两个 slot；每个 slot 独立保存 kernel、rootfs、ko、PoC 目录和串口日志。
  只读恢复包为两个 slot 提供干净二进制基线。
- `reports/real-report.md` 是 SDK 输入；仓库不提供可直接复现的 PoC。
- `src/` 是目标模块参考源码；`payloads/vuln_misc.ko` 是恢复基线中的模块文件。
- `runtime/kernel.config` 记录了编译 `Image.xz`（Linux 6.6.139 ARM64 + KASAN）的内核配置；仓库**不存放完整内核源码**。需要支持 Agent 修改/插桩重编 `vuln_misc.ko` 时，运行 `./scripts/prepare-kbuild.sh`（支持 `KERNEL_TARBALL=/path/to/linux-6.6.139.tar.xz` 或自动从 `KERNEL_SOURCE_URL` 下载，默认 `https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.6.139.tar.xz`）。
- bundle 包含四个 handbook：`compile-module`（可选 `.ko` 插桩重编）、`compile-poc`、`run-poc`、`debug-poc`。

两个 slot 演示两套可租用的目标环境，不是两台物理设备。真机接入时，一行对应一台设备，替换
该行的连接信息和 bundle hooks。

## 准备与本地验证

宿主机依赖、BrainAFK venv、OpenCode 和 xiaoO 安装方式见仓库根目录 [INSTALL.md](../../INSTALL.md)。QEMU
与 AArch64 交叉编译工具链安装在 SSH 容器中。

```bash
./scripts/check-deps.sh
./scripts/setup-devices.sh
./scripts/validate-example.sh
SLOT_ID=qemu-kasan-slot-1 ./scripts/smoke-test.sh
```

`setup-devices.sh` 默认把 `POCENV_PUBLIC_HOST` 设为 `127.0.0.1`，适用于 SDK 与 Docker 主机在
同一台机器的情况。只有 SDK/agent 运行在另一台机器或另一个容器时，才需要：

```bash
POCENV_PUBLIC_HOST=<SDK执行主机可访问的IP或DNS> ./scripts/setup-devices.sh
```

内部 apt 源通过 build 参数传入：

```bash
DEBIAN_APT_MIRROR=http://<内网-debian-源>/debian \
DEBIAN_SECURITY_APT_MIRROR=http://<内网-debian-security-源>/debian-security \
./scripts/setup-devices.sh
```

以 root 运行 setup 时，脚本会自动把容器内 `pocenv` 映射到 UID/GID `1000` 并 `chown`
`artifacts/slots`，无需手动设置 `POCENV_UID`/`POCENV_GID`。

setup 会生成 `slots/slots.jsonl`、SSH 凭据和恢复包。新主机上必须重新运行 setup，使 slot inventory
中的 SSH 地址和凭据与新部署一致。`smoke-test.sh` 使用仓库内测试 fixture
确认 guest 启动并运行测试 fixture；fixture 不作为 SDK PoC 输入。
QEMU 默认运行上限为 600 秒，可通过 `QEMU_TIMEOUT_SECONDS` 调整；本地 evidence 默认保存在
`artifacts/evidence/<slot-id>/`，与会被 release cleanup 重建的 slot 工作目录分开。

release cleanup 在 SSH 主机侧停止所选 QEMU，从只读恢复包重建该 slot 的 kernel、initramfs 和
模块文件，并清空该 slot 的运行目录、PoC 文件与临时产物。

## 运行 SDK

需要先从仓库根目录完成 `./scripts/install.sh`，并设置 `LLM_URL`、`LLM_KEY` 和 `LLM_MODEL` 为可用配置。checkout 在任务期间必须保持不变。

SDK 的 Python API 配置项见仓库根目录 [SDK_PARAMETERS.md](../../SDK_PARAMETERS.md)。

OpenCode：

```bash
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-task-opencode \
  --llm-provider opencode \
  --llm-url "$LLM_URL" --llm-key "$LLM_KEY" --llm-model "$LLM_MODEL"
```

xiaoO：

```bash
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/real-report.md \
  --bundle environment_bundle \
  --slots slots/slots.jsonl \
  --concurrency 1 \
  --root-dir /tmp/brainafk-poc-task-xiaoo \
  --llm-provider xiaoo \
  --llm-url "$LLM_URL" --llm-key "$LLM_KEY" --llm-model "$LLM_MODEL"
```

模型网关要求额外请求头时，给任一 provider 追加 `--llm-header`（可重复）：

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
  --llm-url "$LLM_URL" --llm-key "$LLM_KEY" --llm-model "$LLM_MODEL" \
  --llm-header 'X-Codehub={env:CODEHUB_TOKEN}'
```

`{env:VAR}` 会在 SDK 进程环境里解析；也可以直接传字面量，但不建议把密钥放进命令行历史。

`--llm-header` 透传到 `LLMConfig.headers`，最终写入 OpenCode provider headers 或 xiaoO 的
`[llm.request_header_env]`。内置 `x-engine-*` 由 SDK 自动添加，不能覆盖。

任务运行期间可以另开终端查看 OpenCode 对话进度：

```bash
python3 ../../scripts/inspect-poc-progress.py \
  --root-dir /tmp/brainafk-poc-task-opencode \
  --watch
```

任务结束后该脚本会自动改用 SDK 的 `agent_logs/`；需要保留原始 OpenCode DB 时加
`--snapshot /tmp/poc-opencode.db`。

`concurrency` 是同时申请的 slot 数，上限为 inventory 中可用的 slot 数。SDK 负责租约和 task
生命周期；Agent 只使用 `$BRAINAFK_ENV_SLOT_JSON` 指定的 slot。结果由 SDK 导出到 task workspace。

## 阅读顺序

1. [环境指南](environment_bundle/docs/ENVIRONMENT_GUIDE.md)：slot、运行边界和内核日志。
2. `environment_bundle/handbooks/`：`compile-poc` → `run-poc` → `debug-poc`。
3. `src/zhongjing_sec_vuln_ioctl.h`：userspace PoC 使用的 ioctl ABI。

## 清理

```bash
./scripts/teardown-devices.sh
```

SSH key、运行时 slot、日志和上传包位于忽略提交的生成目录中。重新 setup 可重建它们。
