---
name: compile-poc
description: 将 C PoC 交叉编译为静态 ARM64 ELF，并放入当前租用 slot 的 poc_in/。
---

# 编译静态 ARM64 PoC

## 目标

使用 `aarch64-linux-gnu-gcc -static` 编译 C PoC 为静态 ARM64 ELF，放入当前 slot 的 `poc_in/poc`。

## 执行

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/compile-poc/scripts/build-poc.sh" \
  ./poc.c poc \
  | tee "$BRAINAFK_ARTIFACT_ROOT/compile.log"
```

## 结果

编译成功时输出 `built=<work_dir>/poc_in/poc`。下一步 `run-poc` 会将其注入 guest 的 `/poc` 执行。
