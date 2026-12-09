---
name: compile-lib
description: 在当前租用 slot 内重新编译或插桩编译 libcivetweb.so（启用 ASan 与 zlib）。
---

# 编译或插桩 libcivetweb.so

## 目标

修改当前 slot 工作目录中的 `src/civetweb.c`（或传入自定义源文件）并重新编译 `libcivetweb.so`，用于动态插桩观察 WebSocket 帧解析路径或应用修复补丁。只作用于 `$BRAINAFK_ENV_SLOT_JSON` 指定的 slot。

## 执行

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/compile-lib/scripts/build-lib.sh" \
  | tee "$BRAINAFK_ARTIFACT_ROOT/compile-lib.log"
```

也可以传入本地修改后的 `civetweb.c` 路径，脚本会先把它复制到当前 slot 的 `src/civetweb.c` 再编译：

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/compile-lib/scripts/build-lib.sh" \
  ./instrumented_civetweb.c \
  | tee "$BRAINAFK_ARTIFACT_ROOT/compile-lib.log"
```

## 结果

编译成功时输出 `built_lib=<slot>/build/libcivetweb.so`，日志保存在 `$BRAINAFK_ARTIFACT_ROOT/compile-lib.log`。
