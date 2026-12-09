# openEuler 6.6 URMA + UMDK 混合环境 PoC 示例

本示例将原有 `pocbox` 中的 `euler_urma_kasan_qemu`（openEuler OLK-6.6 ARM64 KASAN 内核 + URMA 模块 + `urma_sim.ko`）与 `umdk_urma_overlay_qemu`（UMDK 用户态组件 + `ums.ko`）整合为标准的 **BrainAFK External `bundle + slots` 混合环境**，且**不将内核或 UMDK 大型二进制/源码放入 Git**。

## 为什么提供两套 Bundle 共享同一套 Slots

同一套后台 QEMU 环境同时承载两类验证视角，因此本例在 `bundles/` 下提供两个独立的 `environment_bundle`，共享同一份 `slots/slots.jsonl`：

| Bundle 路径 | 适用目标 | 重点能力 |
|---|---|---|
| [`bundles/urma-kernel/`](bundles/urma-kernel/docs/ENVIRONMENT_GUIDE.md) | openEuler 内核态 URMA 驱动（`ubcore.ko`、`uburma.ko`、`urma_sim.ko`） | 强调 `/dev/uburma/brainafk_urma0`、debugfs、内核模块插桩重编（`olk_urma_kmod_sdk`）与 KASAN 诊断 |
| [`bundles/umdk-overlay/`](bundles/umdk-overlay/docs/ENVIRONMENT_GUIDE.md) | UMDK 用户态库/工具与 `ums.ko` 混合验证 | 强调 `urma_admin`、`dlock_*`、`urpc_*`、`ums_agent`、`libums-preload.so` 与 `ums.ko` 交互 |

## 准备与本地验证

宿主机需已安装 `qemu-system-aarch64`、`aarch64-linux-gnu-gcc`、`make`、`jq`、`cpio`。

### 方式 A：使用已有最小资产包 / 本地构建目录（推荐快速体验）

```bash
cd examples/openeuler-urma-umdk-qemu

# 若资产不在默认路径，可显式指定：
# UMDK_URMA_ASSET_ARCHIVE_PATH=/path/to/umdk-urma-overlay-min-test-assets.tar.zst ./scripts/setup-devices.sh
./scripts/setup-devices.sh

./scripts/validate-example.sh
./scripts/smoke-test.sh
```

### 方式 B：从最新 openEuler OLK-6.6 与 UMDK 源码仓库从零构建

仓库内保留了完整的 Docker 构建脚本（`runtime/scripts/` 与 `runtime/builder/`）。在联网或指定本地镜像仓后执行：

```bash
cd examples/openeuler-urma-umdk-qemu
./scripts/build-from-source.sh
```

默认拉取 `https://gitee.com/openeuler/kernel.git`（分支 `OLK-6.6`）与 `https://atomgit.com/openeuler/umdk.git`（可通过 `OLK_GIT_URL`、`OLK_GIT_BRANCH`、`UMDK_GIT_URL`、`UMDK_GIT_BRANCH` 或 `OLK_REPO_PATH`、`UMDK_REPO_PATH` 覆盖）。

## 运行 Standalone PoC SDK

验证 UMDK 目标时传 `--bundle bundles/umdk-overlay --report reports/umdk-report.md`；验证 URMA 内核目标时传 `--bundle bundles/urma-kernel --report reports/urma-report.md`：

```bash
../../scripts/run-poc-task.sh \
  --checkout . \
  --report reports/umdk-report.md \
  --bundle bundles/umdk-overlay \
  --slots slots/slots.jsonl \
  --concurrency 2 \
  --root-dir /tmp/brainafk-poc-openeuler-umdk \
  --llm-provider opencode \
  --llm-url "$LLM_URL" --llm-key "$LLM_KEY" --llm-model "$LLM_MODEL"
```

## 清理

```bash
./scripts/teardown-devices.sh
```
