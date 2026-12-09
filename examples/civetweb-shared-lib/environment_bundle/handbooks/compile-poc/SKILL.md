---
name: compile-poc
description: 编译 C PoC 并链接当前租用 slot 的 libcivetweb.so（启用 ASan）。
---

# 编译 PoC

## 目标

将针对 CivetWeb API（如 `mg_start` + WebSocket 客户端触发 `read_websocket`）编写的 C PoC 编译为可执行文件，并链接当前租用 slot 的 `build/libcivetweb.so`。只能使用 `$BRAINAFK_ENV_SLOT_JSON` 指定的 slot。

## 执行

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/compile-poc/scripts/build-poc.sh" \
  ./poc.c poc \
  | tee "$BRAINAFK_ARTIFACT_ROOT/compile.log"
```

脚本会自动加入当前 slot 的 `include/` 头文件路径、`-fsanitize=address -fno-omit-frame-pointer -O1 -g`、`-DNO_SSL -DUSE_WEBSOCKET -DUSE_ZLIB -DMG_EXPERIMENTAL_INTERFACES` 以及 `-Wl,-rpath,<slot>/build`。

## 结果

编译成功时输出 `built=<slot>/build/poc`，完整编译输出保存在 `$BRAINAFK_ARTIFACT_ROOT/compile.log`。
