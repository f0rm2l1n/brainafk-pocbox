# BrainAFK Standalone PoC SDK Example

本仓库用一个可运行的 C PoC 示例展示 Standalone SDK 如何接入 external 环境和 slot inventory。

## 示例

[Linux misc driver](examples/linux-kernel-misc-driver/README.md) 提供一份漏洞报告、一个 ARM64
内核模块和两个独立 QEMU 目标。Agent 编译 C PoC 为静态 ELF，在选中的目标上运行，并用完整的
内核串口日志分析漏洞模块行为。目标内核启用了 KASAN，可提供额外的内核诊断信息。

当前拓扑是一台 Docker SSH 主机容器承载两个 QEMU guest；它演示两个可租用环境的 slot
合同，不代表两台物理设备。接入真机时，为每台设备提供一行 slot，并实现对应的连接、健康检查
和清理 hooks。

## 准备与运行

从干净主机安装 Python SDK、OpenCode 和 xiaoO、导入 Debian base image、启动两个 slot 并运行 PoC task，请按[安装指南](INSTALL.md)操作。运行时可用 `--llm-provider opencode` 或 `--llm-provider xiaoo` 选择 agent CLI；只使用 xiaoO 时可通过 `./scripts/install.sh --provider xiaoo` 安装，不需要 Node.js/npm。

Standalone PoC 的 Python SDK 参数、重试层级和本例 runner 的透传关系见[SDK 参数说明](SDK_PARAMETERS.md)。

模型网关要求 `X-Codehub` 等额外请求头时，runner 支持可重复的
`--llm-header 'NAME=VALUE'`，并推荐用 `{env:VAR}` 引用环境变量中的密钥。该能力需要本仓库
`resources/` 中当前版本的 BrainAFK wheel。

`--llm-header` 会透传到 `LLMConfig.headers`，再由 SDK 写入 OpenCode 的 provider headers 或
xiaoO 的 `[llm.request_header_env]`；`{env:VAR}` 读取启动 runner 的进程环境。

任务运行期间可以用 `scripts/inspect-poc-progress.py` 查看 OpenCode 对话进度：

```bash
python3 scripts/inspect-poc-progress.py --root-dir /tmp/brainafk-poc-task --watch
```

任务结束后会自动回退到 `agent_logs/`，也可以加 `--snapshot` 保存运行中的原始 DB。

```bash
./scripts/install.sh
```

Linux misc driver bundle 只包含 `compile-poc`、`run-poc`、`debug-poc` 三个 handbook。详见[环境指南](examples/linux-kernel-misc-driver/environment_bundle/docs/ENVIRONMENT_GUIDE.md)。

环境准备的两个常见默认值：

- SDK 与 Docker 主机同机时，`POCENV_PUBLIC_HOST` 直接使用默认的 `127.0.0.1`；只有 SDK 在另一台机器/容器时才需要覆盖。
- 以 root 运行 setup 时，脚本会自动把容器内的 `pocenv` 映射到 UID/GID `1000`，无需手动处理。
