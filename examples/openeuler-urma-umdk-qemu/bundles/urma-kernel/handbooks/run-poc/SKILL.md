---
name: run-poc
description: 启动当前租用 slot 的 openEuler ARM64 KASAN QEMU，加载自定义模块并运行 /poc。
---

# 运行 PoC（QEMU）

## 目标

将当前 slot 的 `modules/*.ko`（若 `mod_in/*.ko` 存在则优先覆盖）、`poc_in/poc` 打包进 `run/rootfs-poc.cpio`，在隔离 QEMU guest 中加载 URMA 内核模块并运行 `/poc`，完整串口输出保存到 `run/qemu-serial.log` 与 `$BRAINAFK_ARTIFACT_ROOT/qemu-serial.log`。

## 执行

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/run-poc/scripts/run-poc.sh"
```
