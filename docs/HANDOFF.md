# Handoff

## 目标与实现

用可运行项目说明 BrainAFK Standalone PoC SDK 如何接入 external bundle 和多 slot 环境。
当前示例 `examples/linux-kernel-misc-driver/` 已实现：一台 Docker SSH 主机运行两个独立 ARM64
QEMU guest，`slots.jsonl` 每行对应一个 guest。它演示双环境租用合同，物理设备接入时可按设备
扩展 inventory 并替换连接与生命周期 hooks。

目标是 Linux misc ioctl 模块。Agent 根据报告编写 C PoC，远端交叉编译成静态 ELF，在 guest 中
运行，并以 KASAN 串口报告作为证据。这里使用内核 KASAN，不是用户态 `-fsanitize=address`。
bundle 仅有 `compile-poc`、`run-poc`、`debug-poc` 三个 handbook。

## SDK 合同

- 调用 `brainafk.sdk.BrainAFKPocEngine.start_task()`，传入 checkout、报告、LLM 配置和
  `PocEngineConfig`。
- external 环境使用 `ScanEnvironmentInput(input_kind="external")`，提供 bundle 路径、
  `slots.jsonl` 路径和 `requested_count`。
- 每行 slot 是独立租用资源；Agent 和 hooks 只操作 `$BRAINAFK_ENV_SLOT_JSON` 指定的行。
- BrainAFK 负责租约。bundle hooks 负责所选 slot 的 activate、healthcheck 和 release cleanup。
- task 运行期间 checkout 必须保持不变。共享 SDK caller 位于 `sdk/run_poc_task.py`。

## 目录与状态

- `README.md`：项目入口与快速命令。
- `examples/linux-kernel-misc-driver/README.md`：示例准备、SDK 调用和双 slot 结构。
- `environment_bundle/docs/ENVIRONMENT_GUIDE.md`：Agent 的环境合同。
- `environment_bundle/handbooks/`：编译、运行、诊断三个步骤。
- `resources/`：随仓库提供的 BrainAFK SDK wheel。

示例代码和文档已在本地环境验证 setup、slot healthcheck、QEMU smoke run 与 external bundle
解析；尚未用真实 LLM backend 完成 SDK PoC task。需要更新文档时以上述文件为准，并保持三个
handbook 的 bundle 合同与实际脚本同步。
