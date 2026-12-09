---
name: compile-module
description: 基于 olk_urma_kmod_sdk 重编或插桩 ARM64 内核模块（如 urma_sim.ko），并注入当前 slot。
---

# 编译或插桩 URMA 内核模块

## 目标

修改或插桩内核模块源码（例如 `runtime/simulator/urma_sim.c`），针对当前 slot 的 `sdk_dir`（`olk_urma_kmod_sdk`）编译 ARM64 `.ko` 模块，并放入 `$work_dir/mod_in/`。下次 `run-poc` 会自动将其覆盖进 guest `/lib/modules/`。

## 执行

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/compile-module/scripts/build-module.sh" \
  ./my_urma_sim.c urma_sim \
  | tee "$BRAINAFK_ARTIFACT_ROOT/compile-module.log"
```

## 结果

编译成功时输出 `built_module=<work_dir>/mod_in/<mod_name>.ko`。
