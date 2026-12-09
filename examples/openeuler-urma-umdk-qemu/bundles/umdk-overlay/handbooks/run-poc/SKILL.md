---
name: run-poc
description: 启动当前租用 slot 的 openEuler QEMU，加载 UMDK ums.ko 与 URMA 模块并运行 /poc 或指定 UMDK 命令。
---

# 运行 PoC 或 UMDK 命令（QEMU）

## 目标

将当前 slot 的 `modules/*.ko`（含 `ums.ko`，若 `mod_in/*.ko` 存在则优先覆盖）与 `poc_in/poc` 打包进 `run/rootfs-poc.cpio`，启动 QEMU 并收集完整串口日志。

## 执行

运行已编译的 `/poc`：

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/run-poc/scripts/run-poc.sh"
```

也可以直接传入 guest 内要执行的 UMDK 命令（例如 `urma_admin`、`ums_agent` 等）：

```bash
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/run-poc/scripts/run-poc.sh" "ls -la /dev/uburma/ && which urma_admin"
```
