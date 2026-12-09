---
name: debug-poc
description: 收集当前租用 slot 的运行日志并生成 ASan/插桩诊断摘要到 artifact 目录。
---

# 诊断 PoC 运行日志

## 目标

将当前 slot 的 `run/run.log` 和 `run/run.exit` 保存到 `$BRAINAFK_ARTIFACT_ROOT`，生成 `evidence-status.txt` 摘要，并输出关键日志供分析。

## 执行

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/debug-poc/scripts/collect-evidence.sh"
```

## 结果

会在 `$BRAINAFK_ARTIFACT_ROOT` 下写入：

- `run.log`：完整运行输出（含 ASan 报告及插桩输出）
- `evidence-status.txt`：退出码与 `asan=` 状态摘要
