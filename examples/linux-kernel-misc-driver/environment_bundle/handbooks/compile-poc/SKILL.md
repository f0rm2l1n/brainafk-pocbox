---
name: compile-poc
description: 将 C PoC 编译为静态 AArch64 ELF，并放入当前租用的 slot。
---

# 编译 PoC

## 目标

将针对 misc ioctl 漏洞模块编写的 C PoC 编译为静态 ARM64 ELF，并放入当前租用 slot 的
`poc_in/` 目录。只能使用 `$BRAINAFK_ENV_SLOT_JSON` 指定的 slot，不要自行挑选或访问其他 slot。

guest 使用精简 BusyBox rootfs，没有可供 PoC 使用的共享库，因此必须静态链接。PoC 应按
`src/zhongjing_sec_vuln_ioctl.h` 中的 ioctl ABI 与设备 `/dev/zhongjing-sec_misc` 交互。

## 编译

先在 checkout 中准备好 `poc.c`。如需 ioctl 头文件，编译 helper 会把它一并上传到所选 slot；
`--include` 参数必须写在源文件路径之前：

```bash
set -euo pipefail
mkdir -p "${BRAINAFK_ARTIFACT_ROOT:?}"
"${BRAINAFK_ENV_BUNDLE_ROOT:?}/handbooks/compile-poc/scripts/ssh-build.sh" \
  --include ./src/zhongjing_sec_vuln_ioctl.h ./poc.c poc \
  | tee "$BRAINAFK_ARTIFACT_ROOT/compile.log"
```

helper 使用 SSH 主机上的 AArch64 交叉编译器，以 `-static` 编译。命令最后的 `poc` 是输出文件名；
生成的 ELF 会放入所选 slot 的 `poc_in/poc`，同时头文件会放入该 slot 的 `src/`。如果源文件名或
头文件不同，按实际路径替换命令中的参数。

## 结果

编译成功时，输出会显示 `built=` 和远端 ELF 路径，完整编译输出保存在
`$BRAINAFK_ARTIFACT_ROOT/compile.log`。下一步 `run-poc` 会把 `poc_in/poc` 作为 guest 内的
`/poc` 执行。
