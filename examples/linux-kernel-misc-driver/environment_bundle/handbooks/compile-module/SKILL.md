---
name: compile-module
description: 修改或插桩 vuln_misc.c 后重新编译 ARM64 vuln_misc.ko，并注入当前租用的 slot。
---

# 编译并插桩内核模块（vuln_misc.ko）

## 目标

当需要观察驱动内部分支、变量值或加装调试日志时，可复制并修改 `src/vuln_misc.c`（例如加入 `pr_info(...)`），在 SSH 主机上重新编译 ARM64 `vuln_misc.ko`，并放入当前租用 slot 的 `mod_in/vuln_misc.ko`。下次 `run-poc` 启动 QEMU 时会自动覆盖 `/opt/pocenv/vuln_misc.ko`。

只能使用 `$BRAINAFK_ENV_SLOT_JSON` 指定的 slot，不要修改仓库原始 `src/` 或访问其他 slot。

## 编译

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/compile-module/scripts/ssh-build-module.sh" \
  --include ./src/zhongjing_sec_vuln_ioctl.h ./my_instrumented_vuln_misc.c \
  | tee "$BRAINAFK_ARTIFACT_ROOT/compile-module.log"
```

## 结果

编译成功时输出 `built_module=/srv/pocenv/slots/<slot_id>/mod_in/vuln_misc.ko`，完整编译输出保存在 `$BRAINAFK_ARTIFACT_ROOT/compile-module.log`。如不需要修改驱动，可跳过此步直接使用默认基线模块。
