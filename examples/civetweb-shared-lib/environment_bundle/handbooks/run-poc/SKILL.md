---
name: run-poc
description: 在当前租用 slot 中运行编译好的 PoC 可执行文件并采集 ASan 运行日志。
---

# 运行 PoC

## 目标

在当前租用 slot 的隔离工作目录中执行 `build/poc`（可通过环境变量 `POC_WS_PORT` 读取当前 slot 分配的 `ws_port`），将完整 stdout/stderr（含 ASan 报告与自定义插桩日志）写入 `run/run.log` 与 `$BRAINAFK_ARTIFACT_ROOT/run.log`。

## 执行

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/run-poc/scripts/run-poc.sh"
```

## 说明

- 脚本会自动注入 `LD_LIBRARY_PATH=<slot>/build`、`POC_WS_PORT=<slot.ws_port>` 和 `ASAN_OPTIONS=detect_leaks=0:abort_on_error=1:symbolize=1`。
- 触发 ASan 崩溃时，目标进程通常返回非 0 退出码；`run-poc.sh` 会把真实退出码写入 `run/run.exit` 并正常返回，便于随后通过 `debug-poc` 检查完整日志。
