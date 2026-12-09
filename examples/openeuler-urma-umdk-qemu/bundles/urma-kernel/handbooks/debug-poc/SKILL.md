---
name: debug-poc
description: 收集 QEMU 串口日志并提取 URMA 模块加载、KASAN 报告及退出码摘要到 artifact 目录。
---

# 诊断 QEMU 串口日志

## 目标

将当前 slot 的 `run/qemu-serial.log` 保存到 `$BRAINAFK_ARTIFACT_ROOT`，并输出 `evidence-status.txt` 摘要。

## 执行

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/debug-poc/scripts/collect-evidence.sh"
```
